#import <Cocoa/Cocoa.h>
#import "Settings.h"
#import <IOKit/hidsystem/ev_keymap.h>
#import <IOKit/hidsystem/IOLLEvent.h>
#import <Security/Security.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

static CFMachPortRef tap;

static bool listening(void) {
    return tap && CFMachPortIsValid(tap) && CGEventTapIsEnabled(tap);
}

static struct sockaddr_un address = { .sun_family = AF_UNIX };

static bool privateSocket(void) {
    struct stat st;
    return address.sun_path[0] && lstat(address.sun_path, &st) == 0 &&
           S_ISSOCK(st.st_mode) && st.st_uid == geteuid() && !(st.st_mode & 0077);
}

// Submit a cliamp v2 operation without waiting on the player in the event tap.
// A missing or stale socket leaves the original key event with macOS.
static bool submit(NSString *operation) {
    if (!privateSocket()) return false;
    uid_t uid;
    gid_t gid;
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return false;
    int yes = 1;
    bool sent = false;
    if (fcntl(fd, F_SETFL, O_NONBLOCK) == 0 &&
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes)) == 0 &&
        connect(fd, (struct sockaddr *)&address, sizeof(address)) == 0 &&
        getpeereid(fd, &uid, &gid) == 0 && uid == geteuid()) {
        NSString *line = [NSString stringWithFormat:
            @"{\"version\":2,\"id\":\"key\",\"method\":\"operation.submit\","
             "\"operation\":\"%@\",\"params\":{}}\n", operation];
        const char *bytes = line.UTF8String;
        sent = send(fd, bytes, strlen(bytes), 0) == (ssize_t)strlen(bytes);
    }
    close(fd);
    return sent;
}

typedef NS_ENUM(NSInteger, Mode) { Automatic, Cliamp, Spotify, Browser };
static Mode mode;
static NSString *spotifyError;
static dispatch_queue_t spotifyQueue;

static NSArray<NSString *> *playerNames(void) {
    return @[@"Use Priority Order", @"cliamp", @"Spotify", @"macOS Now Playing"];
}

static NSRunningApplication *spotifyApp(void) {
    return [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.spotify.client"].firstObject;
}

// Match the running process against Spotify's Developer ID, not just its name.
static bool signedBySpotify(pid_t pid) {
    static SecRequirementRef requirement;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        CFStringRef rule = CFSTR("identifier \"com.spotify.client\" and anchor apple generic "
                                  "and certificate leaf[subject.OU] = \"2FNC3A47ZF\"");
        SecRequirementCreateWithString(rule, kSecCSDefaultFlags, &requirement);
    });
    if (!requirement || pid <= 0) return false;
    NSDictionary *attributes = @{(__bridge NSString *)kSecGuestAttributePid: @(pid)};
    SecCodeRef code = NULL;
    if (SecCodeCopyGuestWithAttributes(NULL, (__bridge CFDictionaryRef)attributes,
                                       kSecCSDefaultFlags, &code) != errSecSuccess) return false;
    OSStatus status = SecCodeCheckValidity(code, kSecCSDefaultFlags, requirement);
    CFRelease(code);
    return status == errSecSuccess;
}

static void sendSpotify(NSRunningApplication *spotify, AEEventID command) {
    // Use the running process so a key never launches Spotify. Authorization
    // and replies can block, so keep Apple events off the event tap's thread.
    dispatch_async(spotifyQueue, ^{
        pid_t pid = spotify.processIdentifier;
        if (!signedBySpotify(pid) || spotify.terminated) {
            dispatch_async(dispatch_get_main_queue(), ^{
                spotifyError = @"Couldn’t verify Spotify’s signature";
            });
            return;
        }
        NSAppleEventDescriptor *target = [NSAppleEventDescriptor descriptorWithProcessIdentifier:pid];
        NSAppleEventDescriptor *event = [NSAppleEventDescriptor appleEventWithEventClass:'spfy'
            eventID:command targetDescriptor:target returnID:kAutoGenerateReturnID transactionID:kAnyTransactionID];
        NSError *error = nil;
        NSAppleEventDescriptor *reply = [event sendEventWithOptions:NSAppleEventSendDefaultOptions
            timeout:2 error:&error];
        NSInteger code = error ? error.code : [reply paramDescriptorForKeyword:keyErrorNumber].int32Value;
        dispatch_async(dispatch_get_main_queue(), ^{
            spotifyError = code == errAEEventNotPermitted ? @"Allow Spotify in Automation…" :
                           code ? @"Spotify did not respond" : nil;
        });
    });
}

static bool route(NSString *operation, AEEventID command) {
    if ((mode == Automatic || mode == Cliamp) && submit(operation)) return true;
    if (mode == Automatic || mode == Spotify) {
        NSRunningApplication *spotify = spotifyApp();
        if (spotify && !spotify.terminated && spotify.finishedLaunching) {
            sendSpotify(spotify, command);
            return true;
        }
    }
    // Browsers publish the active media tab to macOS Now Playing. Pass the
    // original event through, preserving native tab selection and long presses.
    return false;
}

static bool handleKey(NSInteger data) {
    static bool claimed[NX_KEYTYPE_REWIND + 1];
    unsigned key = (data >> 16) & 0xffff;
    NSString *operation;
    AEEventID command;
    switch (key) {
        case NX_KEYTYPE_PLAY: operation = @"toggle"; command = 'PlPs'; break;
        case NX_KEYTYPE_FAST:
        case NX_KEYTYPE_NEXT: operation = @"next"; command = 'Next'; break;
        case NX_KEYTYPE_REWIND:
        case NX_KEYTYPE_PREVIOUS: operation = @"prev"; command = 'Prev'; break;
        default: return false;
    }
    // Match repeats and releases to the original press, even if the player exits.
    unsigned state = (data >> 8) & 0xff;
    if (state == NX_KEYDOWN && !(data & 1)) claimed[key] = route(operation, command);
    bool swallow = claimed[key];
    if (state == NX_KEYUP) claimed[key] = false;
    return swallow;
}

static CGEventRef filter(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *context) {
    (void)proxy;
    (void)context;
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        CGEventTapEnable(tap, true);
    } else if (type == NX_SYSDEFINED) {
        @autoreleasepool {
            NSEvent *key = [NSEvent eventWithCGEvent:event];
            if (key.subtype == NX_SUBTYPE_AUX_CONTROL_BUTTONS && handleKey(key.data1)) return NULL;
        }
    }
    return event;
}

// Available since macOS 14.4, but missing from the pinned SDK headers.
@interface NSMenuItem (Subtitle)
@property(copy) NSString *subtitle;
@end

// Draw in points, so AppKit can render a crisp template at either display scale.
static NSImage *menuIcon(void) {
    NSImage *image = [NSImage imageWithSize:NSMakeSize(18, 18) flipped:NO
        drawingHandler:^BOOL(NSRect rect) {
            (void)rect;
            [NSColor.blackColor set];
            NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(2.25, 1.0, 13.5, 13.5)];
            ring.lineWidth = 1.65;
            [ring stroke];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(6.75, 16, 4.5, 1.75)
                                             xRadius:0.875 yRadius:0.875] fill];
            NSBezierPath *button = [NSBezierPath bezierPath];
            [button moveToPoint:NSMakePoint(14.15, 14.8)];
            [button lineToPoint:NSMakePoint(15.6, 13.55)];
            button.lineWidth = 1.6;
            button.lineCapStyle = NSLineCapStyleRound;
            [button stroke];
            NSBezierPath *play = [NSBezierPath bezierPath];
            [play moveToPoint:NSMakePoint(7.5, 10.6)];
            [play lineToPoint:NSMakePoint(12, 7.75)];
            [play lineToPoint:NSMakePoint(7.5, 4.9)];
            [play closePath];
            play.lineJoinStyle = NSLineJoinStyleRound;
            play.lineWidth = 1.15;
            [play fill];
            [play stroke];
            return YES;
        }];
    image.template = YES;
    image.accessibilityDescription = @"Playtime";
    return image;
}

@interface Playtime : NSObject <NSApplicationDelegate, NSMenuDelegate, SettingsDelegate>
@property(nonatomic, strong) Settings *preferences;
@property(nonatomic, strong) NSStatusItem *item;
@end

@implementation Playtime

- (void)updateToolTip {
    BOOL pending = !listening() && mode != Browser;
    self.item.button.toolTip = pending ? @"Playtime · Permissive Mode is off. macOS chooses the player."
        : [@"Playtime · " stringByAppendingString:playerNames()[mode]];
}

- (void)installTap:(NSTimer *)timer {
    // An Accessibility trust result is advisory. Only an enabled event tap
    // means the media keys can actually be intercepted.
    if (listening()) return;
    if (!timer || tap) [self updateToolTip];
    if (tap) {
        CFMachPortInvalidate(tap);
        CFRelease(tap);
        tap = NULL;
    }
    // Never prompt for access during background retries.
    if (!AXIsProcessTrusted() && !CGPreflightPostEventAccess()) return;
    tap = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap, kCGEventTapOptionDefault,
                           CGEventMaskBit(NX_SYSDEFINED), filter, NULL);
    if (!tap) return;
    CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, tap, 0);
    CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
    CFRelease(source);
    if (listening()) [self updateToolTip];
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@".config/cliamp/cliamp.sock"];
    if (![path getFileSystemRepresentation:address.sun_path maxLength:sizeof(address.sun_path)]) {
        address.sun_path[0] = 0;
    }
    spotifyQueue = dispatch_queue_create("com.joshpadnick.Playtime.spotify", DISPATCH_QUEUE_SERIAL);
    mode = [NSUserDefaults.standardUserDefaults integerForKey:@"mode"];
    if (mode < Automatic || mode > Browser) mode = Automatic;

    self.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    self.item.button.image = menuIcon();
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Playtime"];
    menu.delegate = self;
    self.item.menu = menu;

    [self installTap:nil];
    [NSTimer scheduledTimerWithTimeInterval:3 target:self selector:@selector(refresh:)
                                 userInfo:nil repeats:YES];
}

- (void)refresh:(NSTimer *)timer {
    [self installTap:timer];
    if (self.preferences.window.visible) {
        [self refreshSettings];
        [self.preferences refreshBrowser];
    }
}

- (void)choose:(NSMenuItem *)sender {
    mode = sender.tag;
    [NSUserDefaults.standardUserDefaults setInteger:mode forKey:@"mode"];
    if (self.preferences.window.visible) [self refreshSettings];
    [self updateToolTip];
}

- (void)enableRouting:(id)sender {
    (void)sender;
    if (!listening()) {
        NSAlert *warning = [NSAlert new];
        warning.messageText = @"Turn on Permissive Mode?";
        warning.informativeText =
            @"Playtime can send media keys directly to your preferred player when it’s available, even if other apps try to take over.\n\n"
             "The required macOS permission can let Playtime control other apps and read, change, or delete all your data.\n\n"
             "We recommend adjusting your browser’s media key setting first. It needs no extra permissions.";
        [warning addButtonWithTitle:@"Keep Off"];
        [warning addButtonWithTitle:@"Open System Settings"];
        [NSApp activate];
        if ([warning runModal] != NSAlertSecondButtonReturn) return;
        NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
        // An ad hoc build may share its display name with a previous install.
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[NSBundle.mainBundle.bundleURL]];
    }
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:
        @"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
}

- (void)refreshSettings {
    BOOL active = listening();
    BOOL spotify = spotifyApp().finishedLaunching;
    NSString *detail;
    if (mode == Browser) {
        detail = @"Use the active app or browser tab.";
    } else if (!active) {
        detail = @"Only used when Permissive Mode is on.";
    } else if (mode == Automatic) {
        detail = @"cliamp → Spotify → macOS Now Playing";
    } else {
        BOOL available = mode == Cliamp ? privateSocket() : spotify;
        detail = available ? @"Receives Play/Pause, Previous, and Next." : @"Not running. Using macOS Now Playing.";
    }
    [self.preferences updateRouting:active selection:mode detail:detail
                       spotifyError:spotify ? spotifyError : nil];
}

- (void)settings:(id)sender {
    (void)sender;
    BOOL firstOpen = !self.preferences;
    if (firstOpen) self.preferences = [[Settings alloc] initWithDelegate:self players:playerNames()];
    [self refreshSettings];
    [self.preferences refreshBrowser];
    if (firstOpen) [self.preferences.window center];
    // Wait until the status menu has finished restoring the previous app's focus.
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.preferences bringToFront];
    });
}

- (void)populateMenu:(NSMenu *)menu active:(BOOL)active {
    [menu removeAllItems];
    NSArray *titles = playerNames();
    NSArray *symbols = @[@"arrow.triangle.branch", @"terminal", @"music.note", @"play.circle"];
    BOOL cliamp = privateSocket(), spotify = spotifyApp().finishedLaunching;
    BOOL warning = active && spotify && spotifyError != nil;
    [menu addItem:[NSMenuItem sectionHeaderWithTitle:@"Preferred Player"]];
    for (Mode choice = Automatic; choice <= Browser; choice++) {
        BOOL closed = (choice == Cliamp && !cliamp) || (choice == Spotify && !spotify);
        NSString *title = closed ? [titles[choice] stringByAppendingString:@" (not running)"] : titles[choice];
        NSMenuItem *row = [menu addItemWithTitle:title action:@selector(choose:) keyEquivalent:@""];
        row.target = self;
        row.tag = choice;
        row.image = [NSImage imageWithSystemSymbolName:symbols[choice] accessibilityDescription:nil];
        row.state = mode == choice ? NSControlStateValueOn : NSControlStateValueOff;
        if (!active && choice == mode && choice != Browser) row.subtitle = @"macOS chooses · Permissive Mode is off";
        if (choice == Automatic) row.toolTip = @"Try cliamp, then Spotify, then macOS Now Playing.";
        if (closed) row.toolTip = @"Use macOS Now Playing until this player opens.";
        if (choice == Browser) row.toolTip = @"Let macOS choose the active app or browser tab.";
        if (choice == Automatic) [menu addItem:NSMenuItem.separatorItem];
    }
    [menu addItem:NSMenuItem.separatorItem];
    NSMenuItem *settings = [menu addItemWithTitle:@"Settings…" action:@selector(settings:) keyEquivalent:@","];
    settings.target = self;
    settings.image = [NSImage imageWithSystemSymbolName:warning ? @"exclamationmark.triangle" : @"gearshape"
                               accessibilityDescription:warning ? spotifyError : nil];
    if (warning) settings.toolTip = spotifyError;
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:@"Quit Playtime" action:@selector(terminate:) keyEquivalent:@"q"];
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [self populateMenu:menu active:listening()];
}
@end

int main(void) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) Playtime *delegate = [Playtime new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
