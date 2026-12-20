#import <Cocoa/Cocoa.h>
#import "BraveSetup.h"
#import <IOKit/hidsystem/ev_keymap.h>
#import <IOKit/hidsystem/IOLLEvent.h>
#import <Security/Security.h>
#import <ServiceManagement/ServiceManagement.h>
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

// This AppKit property is available since macOS 14.4 but missing from the pinned SDK headers.
@interface NSMenuItem (Subtitle)
@property(copy) NSString *subtitle;
@end

// Draw in points, so AppKit can render a crisp template at either display scale.
static NSImage *menuIcon(BOOL needsPermission) {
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
            if (needsPermission) {
                [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(8, 7, 2, 4.75)
                                                 xRadius:1 yRadius:1] fill];
                [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(8, 3.9, 2, 2)] fill];
            } else {
                NSBezierPath *play = [NSBezierPath bezierPath];
                [play moveToPoint:NSMakePoint(7.5, 10.6)];
                [play lineToPoint:NSMakePoint(12, 7.75)];
                [play lineToPoint:NSMakePoint(7.5, 4.9)];
                [play closePath];
                play.lineJoinStyle = NSLineJoinStyleRound;
                play.lineWidth = 1.15;
                [play fill];
                [play stroke];
            }
            return YES;
        }];
    image.template = YES;
    image.accessibilityDescription = @"Playtime";
    return image;
}

@interface Playtime : NSObject <NSApplicationDelegate, NSMenuDelegate>
@property(nonatomic, strong) NSStatusItem *item;
@property(nonatomic, strong) BraveSetup *braveSetup;
@end

@implementation Playtime

- (void)installTap:(NSTimer *)timer {
    // An Accessibility trust result is advisory. Only an enabled event tap
    // means the media keys can actually be intercepted.
    if (listening()) return;
    if (!timer || tap) {
        self.item.button.image = menuIcon(NO);
        self.item.button.toolTip = @"Playtime · macOS handles media keys";
    }
    if (tap) {
        CFMachPortInvalidate(tap);
        CFRelease(tap);
        tap = NULL;
    }
    // Let users address the browser conflict without any global access.
    if (!AXIsProcessTrusted() && !CGPreflightPostEventAccess()) return;
    tap = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap, kCGEventTapOptionDefault,
                           CGEventMaskBit(NX_SYSDEFINED), filter, NULL);
    if (!tap) return;
    CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, tap, 0);
    CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
    CFRelease(source);
    if (!listening()) return;
    self.item.button.image = menuIcon(NO);
    self.item.button.toolTip = @"Playtime · Priority routing enabled";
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
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Playtime"];
    menu.delegate = self;
    self.item.menu = menu;

    [self installTap:nil];
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (!listening() && ![defaults boolForKey:@"offeredBraveSetup"] &&
        BraveSetup.detectBrave != BraveMissing) {
        [defaults setBool:YES forKey:@"offeredBraveSetup"];
        [self reviewBrave:nil];
    }
    [NSTimer scheduledTimerWithTimeInterval:3 target:self selector:@selector(installTap:)
                                 userInfo:nil repeats:YES];
}

- (void)choose:(NSMenuItem *)sender {
    mode = sender.tag;
    [NSUserDefaults.standardUserDefaults setInteger:mode forKey:@"mode"];
}

- (void)reviewBrave:(id)sender {
    (void)sender;
    if (!self.braveSetup) self.braveSetup = [BraveSetup new];
    NSString *player = privateSocket() ? @"cliamp" : spotifyApp().finishedLaunching ? @"Spotify" : nil;
    [self.braveSetup showForPlayer:player];
}

- (void)settings:(NSMenuItem *)sender {
    if (!sender.tag) {
        NSAlert *warning = [NSAlert new];
        warning.messageText = @"Allow system-wide media key routing?";
        warning.informativeText = @"This optional macOS permission lets Playtime intercept playback keys. It also grants broad control over your apps and data. You can check Brave’s media settings without granting it.";
        [warning addButtonWithTitle:@"Cancel"];
        [warning addButtonWithTitle:@"Open System Settings"];
        if ([warning runModal] != NSAlertSecondButtonReturn) return;
        self.item.button.image = menuIcon(YES);
        NSDictionary *options = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
        AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
        // An ad hoc build may share its display name with a previous install.
        [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[NSBundle.mainBundle.bundleURL]];
    }
    NSString *section = sender.tag ? @"Privacy_Automation" : @"Privacy_Accessibility";
    NSString *url = [@"x-apple.systempreferences:com.apple.preference.security?" stringByAppendingString:section];
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:url]];
}

- (void)toggleLogin:(NSMenuItem *)sender {
    (void)sender;
    SMAppService *login = SMAppService.mainAppService;
    if (login.status == SMAppServiceStatusRequiresApproval) {
        [SMAppService openSystemSettingsLoginItems];
        return;
    }
    NSError *error = nil;
    BOOL changed = login.status == SMAppServiceStatusEnabled
        ? [login unregisterAndReturnError:&error] : [login registerAndReturnError:&error];
    if (!changed && error) {
        [[NSAlert alertWithError:error] runModal];
    } else if (login.status == SMAppServiceStatusRequiresApproval) {
        [SMAppService openSystemSettingsLoginItems];
    }
}

- (void)menuNeedsUpdate:(NSMenu *)menu {
    [self populateMenu:menu brave:BraveSetup.detectBrave];
}

- (void)populateMenu:(NSMenu *)menu brave:(BraveState)brave {
    [menu removeAllItems];
    BOOL hasCliamp = privateSocket();
    BOOL hasSpotify = spotifyApp().finishedLaunching;
    NSString *current = hasCliamp ? @"cliamp" : hasSpotify ? @"Spotify" : @"Browser / macOS";
    [menu addItem:[NSMenuItem sectionHeaderWithTitle:@"Playtime"]];
    BOOL active = listening();
    if (brave != BraveMissing) {
        NSMenuItem *browser = [menu addItemWithTitle:@"Check Brave Media Keys…" action:@selector(reviewBrave:)
                                       keyEquivalent:@""];
        browser.target = self;
        browser.image = [NSImage imageWithSystemSymbolName:@"globe" accessibilityDescription:nil];
        browser.subtitle = [BraveSetup summary:brave player:hasCliamp ? @"cliamp" : hasSpotify ? @"Spotify" : nil];
    }
    if (!active) {
        NSMenuItem *setup = [menu addItemWithTitle:@"Enable Priority Routing…" action:@selector(settings:)
                                    keyEquivalent:@""];
        setup.target = self;
        setup.image = [NSImage imageWithSystemSymbolName:@"arrow.triangle.branch" accessibilityDescription:nil];
        setup.subtitle = @"Optional · Requires system-wide access";
        [menu addItem:NSMenuItem.separatorItem];
        [menu addItem:[NSMenuItem sectionHeaderWithTitle:@"macOS handles media keys"]];
    } else if (brave != BraveMissing) {
        [menu addItem:NSMenuItem.separatorItem];
    }
    if (spotifyError && hasSpotify) {
        NSMenuItem *error = [menu addItemWithTitle:spotifyError action:@selector(settings:) keyEquivalent:@""];
        error.target = self;
        error.tag = 1;
    }
    NSArray *titles = @[@"Automatic", @"cliamp", @"Spotify", @"Browser / macOS"];
    NSArray *symbols = @[@"arrow.triangle.branch", @"terminal", @"music.note", @"globe"];
    for (Mode choice = Automatic; choice <= Browser; choice++) {
        NSMenuItem *row = [menu addItemWithTitle:titles[choice] action:active ? @selector(choose:) : NULL keyEquivalent:@""];
        row.target = self;
        row.tag = choice;
        row.image = [NSImage imageWithSystemSymbolName:symbols[choice] accessibilityDescription:nil];
        row.state = active && mode == choice ? NSControlStateValueOn : NSControlStateValueOff;
        if (choice == Automatic) {
            if (active && mode == Automatic) {
                row.subtitle = [@"Currently " stringByAppendingString:current];
            } else {
                row.subtitle = @"cliamp → Spotify → Browser / macOS";
            }
            row.toolTip = @"cliamp → Spotify → Browser / macOS";
            [menu addItem:NSMenuItem.separatorItem];
        } else if ((choice == Cliamp && !hasCliamp) || (choice == Spotify && !hasSpotify)) {
            row.subtitle = @"Not running";
        } else if (choice == Browser) {
            row.subtitle = @"Use the system’s Now Playing app";
        }
    }
    [menu addItem:NSMenuItem.separatorItem];
    // A package manager can already own startup. Avoid a second login item.
    BOOL managed = [NSProcessInfo.processInfo.arguments containsObject:@"--managed-login"];
    NSMenuItem *login = [menu addItemWithTitle:@"Start at Login"
                          action:managed ? NULL : @selector(toggleLogin:) keyEquivalent:@""];
    login.target = self;
    if (managed) {
        login.state = NSControlStateValueOn;
        login.subtitle = @"Managed by your login agent";
    } else {
        SMAppServiceStatus status = SMAppService.mainAppService.status;
        login.state = status == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
        if (status == SMAppServiceStatusRequiresApproval) login.subtitle = @"Approve in System Settings…";
    }
    [menu addItemWithTitle:@"Quit Playtime" action:@selector(terminate:) keyEquivalent:@"q"];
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
