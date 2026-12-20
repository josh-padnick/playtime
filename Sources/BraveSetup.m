#import "BraveSetup.h"
#import <CoreAudio/CoreAudio.h>

static NSString *const braveID = @"com.brave.Browser";
static NSString *const flagsAddress = @"brave://flags/#hardware-media-key-handling";

// Only query an output activity bit for Brave and its audio helpers. No audio
// capture, browser profiles, process arguments, tab inspection, or key logging.
static BraveState braveOutput(void) {
    AudioObjectPropertyAddress list = { kAudioHardwarePropertyProcessObjectList,
        kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain };
    AudioObjectPropertyAddress bundle = list, output = list;
    bundle.mSelector = kAudioProcessPropertyBundleID;
    output.mSelector = kAudioProcessPropertyIsRunningOutput;
    UInt32 bytes = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &list, 0, NULL, &bytes) ||
        !bytes || bytes > 1024 * 1024) return BraveOpen;
    NSMutableData *storage = [NSMutableData dataWithLength:bytes];
    AudioObjectID *ids = storage.mutableBytes;
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &list, 0, NULL, &bytes, ids))
        return BraveOpen;

    BraveState result = BraveOpen;
    for (NSUInteger i = 0; i < bytes / sizeof(*ids); i++) {
        CFStringRef value = NULL;
        UInt32 size = sizeof(value);
        if (AudioObjectGetPropertyData(ids[i], &bundle, 0, NULL, &size, &value)) continue;
        NSString *identifier = CFBridgingRelease(value);
        if (![identifier isEqualToString:braveID] &&
            ![identifier isEqualToString:@"com.brave.Browser.helper"]) continue;
        UInt32 running = 0;
        size = sizeof(running);
        if (AudioObjectGetPropertyData(ids[i], &output, 0, NULL, &size, &running)) continue;
        if (running) return BravePlaying;
        result = BraveIdle;
    }
    return result;
}

static NSTextField *label(NSString *text, NSFont *font, NSColor *color) {
    NSTextField *field = [NSTextField wrappingLabelWithString:text];
    field.font = font;
    field.textColor = color;
    field.preferredMaxLayoutWidth = 404;
    field.selectable = NO;
    return field;
}

@interface BraveSetup ()
@property(nonatomic, strong) NSWindow *window;
@property(nonatomic, strong) NSTextField *summaryLabel;
@property(nonatomic, strong) NSTextField *result;
@property(nonatomic, strong) NSButton *test;
@property(nonatomic, strong) NSButton *openButton;
@property(nonatomic, strong) NSTimer *timer;
@end

@implementation BraveSetup

+ (BraveState)detectBrave {
    if ([NSRunningApplication runningApplicationsWithBundleIdentifier:braveID].count) return BraveOpen;
    return [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:braveID]
        ? BraveInstalled : BraveMissing;
}

+ (NSString *)summary:(BraveState)state player:(NSString *)player {
    if (state == BravePlaying) return @"Brave has an active audio stream";
    if (state == BraveIdle || state == BraveOpen) {
        if (player.length) return [NSString stringWithFormat:@"Brave and %@ are both open", player];
        return @"Brave is running";
    }
    return state == BraveInstalled ? @"Brave is installed" : @"Brave is closed or unavailable";
}

+ (BOOL)outputChangedFrom:(BraveState)initial to:(BraveState)current {
    return (initial == BraveIdle && current == BravePlaying) ||
           (initial == BravePlaying && current == BraveIdle);
}

- (void)stopTest {
    [self.timer invalidate];
    self.timer = nil;
    self.test.title = @"Test Play/Pause";
}

- (void)windowWillClose:(NSNotification *)notification {
    (void)notification;
    [self stopTest];
}

- (void)testKey:(id)sender {
    (void)sender;
    if (self.timer) {
        [self stopTest];
        self.result.stringValue = @"Test canceled.";
        return;
    }
    BraveState initial = braveOutput();
    if (initial == BraveOpen) {
        self.result.stringValue = @"Play a video in Brave first, then try the test again.";
        return;
    }
    self.result.stringValue = @"Press your keyboard’s Play/Pause button once in the next 10 seconds.";
    self.test.title = @"Cancel Test";
    NSTimeInterval deadline = NSProcessInfo.processInfo.systemUptime + 10;
    __weak BraveSetup *weakSelf = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
        BraveSetup *setup = weakSelf;
        if (!setup) { [timer invalidate]; return; }
        BraveState current = braveOutput();
        if ([BraveSetup outputChangedFrom:initial to:current]) {
            setup.result.stringValue = @"Brave’s audio changed. If that followed your key press, disable the flag below.";
        } else if (NSProcessInfo.processInfo.systemUptime < deadline) {
            return;
        } else if (current == BraveOpen) {
            setup.result.stringValue = @"Brave’s audio status became unavailable. Play a video and try again.";
        } else {
            setup.result.stringValue = @"No Brave audio change detected. If your music player responded, you’re set.";
        }
        [setup stopTest];
    }];
}

- (void)openBrave:(id)sender {
    (void)sender;
    [self stopTest];
    NSURL *url = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:braveID];
    if (!url) {
        self.result.stringValue = @"Couldn’t find Brave Browser.";
        return;
    }
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    [board clearContents];
    if (![board setString:flagsAddress forType:NSPasteboardTypeString]) {
        self.result.stringValue = @"Select and copy the address below, then paste it into Brave.";
        return;
    }
    self.result.stringValue = @"Address copied. Paste it into Brave’s address bar and press Return.";
    [NSWorkspace.sharedWorkspace openApplicationAtURL:url
        configuration:NSWorkspaceOpenConfiguration.configuration
        completionHandler:^(NSRunningApplication *app, NSError *error) {
            (void)app;
            if (error) dispatch_async(dispatch_get_main_queue(), ^{
                self.result.stringValue = @"Address copied. Open Brave manually and paste it into the address bar.";
            });
        }];
}

- (void)buildWindow {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 460, 490)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
        backing:NSBackingStoreBuffered defer:NO];
    self.window = window;
    window.title = @"Playtime";
    window.releasedWhenClosed = NO;
    window.delegate = self;
    NSStackView *stack = [NSStackView new];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 10;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [window.contentView addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:window.contentView.leadingAnchor constant:28],
        [stack.topAnchor constraintEqualToAnchor:window.contentView.topAnchor constant:24],
        [stack.widthAnchor constraintEqualToConstant:404]
    ]];

    NSFont *heading = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
    NSFont *body = [NSFont systemFontOfSize:13];
    NSColor *primary = NSColor.labelColor, *secondary = NSColor.secondaryLabelColor;
    self.summaryLabel = label(@"", [NSFont systemFontOfSize:12 weight:NSFontWeightMedium], secondary);
    [stack addArrangedSubview:self.summaryLabel];
    [stack addArrangedSubview:label(@"Keep media keys with your music player", [NSFont boldSystemFontOfSize:21], primary)];
    [stack addArrangedSubview:label(@"A video in Brave can take over Play/Pause, Previous, and Next. You can change this in Brave without granting Playtime system access.", body, primary)];
    [stack setCustomSpacing:20 afterView:stack.arrangedSubviews.lastObject];
    [stack addArrangedSubview:label(@"1. Check which app responds", heading, primary)];
    self.result = label(@"", body, secondary);
    [self.result.heightAnchor constraintGreaterThanOrEqualToConstant:36].active = YES;
    [stack addArrangedSubview:self.result];
    self.test = [NSButton buttonWithTitle:@"Test Play/Pause" target:self action:@selector(testKey:)];
    [stack addArrangedSubview:self.test];
    [stack setCustomSpacing:20 afterView:self.test];
    [stack addArrangedSubview:label(@"2. If Brave responds, change this flag", heading, primary)];
    NSTextField *address = [NSTextField labelWithString:flagsAddress];
    address.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
    address.selectable = YES;
    [stack addArrangedSubview:address];
    [stack addArrangedSubview:label(@"Paste the address into Brave and press Return. Set Hardware Media Key Handling to Disabled and relaunch Brave. Choose Default to undo.", body, primary)];
    [stack addArrangedSubview:label(@"Brave will stop using media keys across all tabs. macOS will still choose between other players.", body, secondary)];
    [stack setCustomSpacing:16 afterView:stack.arrangedSubviews.lastObject];
    self.openButton = [NSButton buttonWithTitle:@"Copy Address & Open Brave" target:self action:@selector(openBrave:)];
    NSButton *done = [NSButton buttonWithTitle:@"Done" target:window action:@selector(performClose:)];
    done.keyEquivalent = @"\r";
    NSStackView *actions = [NSStackView new];
    [actions addView:self.openButton inGravity:NSStackViewGravityLeading];
    [actions addView:done inGravity:NSStackViewGravityTrailing];
    [stack addArrangedSubview:actions];
    for (NSView *view in stack.arrangedSubviews) {
        if (![view isKindOfClass:NSButton.class])
            [view.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
    }
    [window center];
}

- (void)showForPlayer:(NSString *)player {
    if (!self.window) [self buildWindow];
    [self stopTest];
    BraveState state = BraveSetup.detectBrave;
    if (state == BraveOpen) state = braveOutput();
    self.summaryLabel.stringValue = [BraveSetup summary:state player:player];
    self.result.stringValue = @"Play a video in Brave with your music player open. Start the test, then press Play/Pause. No sound is recorded.";
    [self.window.contentView layoutSubtreeIfNeeded];
    NSView *stack = self.window.contentView.subviews.firstObject;
    [self.window setContentSize:NSMakeSize(460, ceil(stack.fittingSize.height) + 50)];
    [NSApp activate];
    [self.window makeKeyAndOrderFront:nil];
}
@end
