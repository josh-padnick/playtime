#import "Settings.h"
#import "BrowserStatus.h"
#import <ServiceManagement/ServiceManagement.h>

// An accessory app has no main menu to handle the standard window shortcut.
@interface SettingsWindow : NSWindow
@end

@implementation SettingsWindow
- (BOOL)performKeyEquivalent:(NSEvent *)event {
    if ((event.modifierFlags & NSEventModifierFlagDeviceIndependentFlagsMask) == NSEventModifierFlagCommand &&
        [event.charactersIgnoringModifiers isEqualToString:@"w"]) {
        [self performClose:nil];
        return YES;
    }
    return [super performKeyEquivalent:event];
}

- (void)cancelOperation:(id)sender {
    [self performClose:sender];
}
@end

static NSTextField *caption(void) {
    NSTextField *text = [NSTextField labelWithString:@""];
    text.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    text.textColor = NSColor.secondaryLabelColor;
    return text;
}

static NSImageView *rowIcon(NSString *symbol, NSColor *color) {
    NSImageView *icon = [NSImageView imageViewWithImage:
        [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:nil]];
    icon.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:17
        weight:NSFontWeightMedium];
    icon.contentTintColor = color;
    [icon.widthAnchor constraintEqualToConstant:24].active = YES;
    return icon;
}

static NSStackView *row(NSImageView *icon, NSTextField *title, NSTextField *detail, NSView *control) {
    NSStackView *labels = [NSStackView stackViewWithViews:@[title, detail]];
    labels.orientation = NSUserInterfaceLayoutOrientationVertical;
    labels.alignment = NSLayoutAttributeLeading;
    labels.spacing = 3;
    NSStackView *line = [NSStackView stackViewWithViews:@[icon, labels, control]];
    line.alignment = NSLayoutAttributeCenterY;
    line.distribution = NSStackViewDistributionFill;
    [line.heightAnchor constraintEqualToConstant:62].active = YES;
    line.spacing = 12;
    line.edgeInsets = NSEdgeInsetsMake(0, 14, 0, 14);
    [labels setHuggingPriority:NSLayoutPriorityDefaultLow forOrientation:NSLayoutConstraintOrientationHorizontal];
    [control setContentHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    [control setContentCompressionResistancePriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    return line;
}

static void section(NSStackView *stack, NSString *title, NSString *note, NSArray<NSView *> *rows,
                    NSString *explanation) {
    NSTextField *heading = [NSTextField labelWithString:title];
    heading.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
    NSStackView *header = [NSStackView stackViewWithViews:@[heading]];
    header.alignment = NSLayoutAttributeFirstBaseline;
    if (note) {
        NSTextField *label = caption();
        label.stringValue = note;
        [header addArrangedSubview:label];
    }
    [stack addArrangedSubview:header];
    [stack setCustomSpacing:8 afterView:header];
    NSBox *box = [NSBox new];
    box.boxType = NSBoxCustom;
    box.borderWidth = 1;
    box.borderColor = NSColor.separatorColor;
    box.fillColor = [NSColor.labelColor colorWithAlphaComponent:0.035];
    box.cornerRadius = 11;
    box.contentViewMargins = NSZeroSize;
    NSStackView *group = [NSStackView new];
    group.orientation = NSUserInterfaceLayoutOrientationVertical;
    group.alignment = NSLayoutAttributeLeading;
    group.spacing = 0;
    group.translatesAutoresizingMaskIntoConstraints = NO;
    [box.contentView addSubview:group];
    [NSLayoutConstraint activateConstraints:@[
        [group.topAnchor constraintEqualToAnchor:box.contentView.topAnchor],
        [group.bottomAnchor constraintEqualToAnchor:box.contentView.bottomAnchor],
        [group.leadingAnchor constraintEqualToAnchor:box.contentView.leadingAnchor],
        [group.trailingAnchor constraintEqualToAnchor:box.contentView.trailingAnchor],
    ]];
    for (NSView *view in rows) {
        if (group.arrangedSubviews.count) {
            NSBox *divider = [NSBox new];
            divider.boxType = NSBoxSeparator;
            divider.translatesAutoresizingMaskIntoConstraints = NO;
            [view addSubview:divider];
            [NSLayoutConstraint activateConstraints:@[
                [divider.leadingAnchor constraintEqualToAnchor:view.leadingAnchor constant:50],
                [divider.trailingAnchor constraintEqualToAnchor:view.trailingAnchor constant:-14],
                [divider.topAnchor constraintEqualToAnchor:view.topAnchor],
            ]];
        }
        [group addArrangedSubview:view];
        [view.widthAnchor constraintEqualToAnchor:group.widthAnchor].active = YES;
    }
    [stack addArrangedSubview:box];
    [box.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
    if (explanation) {
        NSTextField *hint = [NSTextField wrappingLabelWithString:explanation];
        hint.font = [NSFont systemFontOfSize:12];
        hint.textColor = NSColor.secondaryLabelColor;
        hint.preferredMaxLayoutWidth = 458;
        [stack setCustomSpacing:8 afterView:box];
        [stack addArrangedSubview:hint];
        [hint.widthAnchor constraintEqualToAnchor:stack.widthAnchor].active = YES;
    }
}

@interface Settings ()
@property(nonatomic, weak) id<SettingsDelegate> settingsDelegate;
@property(nonatomic, strong) NSStackView *stack;
@property(nonatomic, strong) NSTextField *routingDetail, *playerDetail, *loginDetail, *spotifyDetail;
@property(nonatomic, strong) NSButton *enable, *approve;
@property(nonatomic, strong) NSPopUpButton *player;
@property(nonatomic, strong) NSSwitch *login;
@property(nonatomic, strong) NSView *spotifyRow, *browserDetails;
@property(nonatomic, strong) BrowserStatus *browser;
@property(nonatomic, strong) NSImageView *browserIcon;
@property(nonatomic, strong) NSTextField *browserName, *browserSummary, *instructions, *address;
@property(nonatomic, strong) NSButton *detailsButton, *openButton;
@property(nonatomic) BOOL readingBrowser;
@end

@implementation Settings
- (instancetype)initWithDelegate:(id<SettingsDelegate>)delegate players:(NSArray<NSString *> *)players {
    NSWindow *window = [[SettingsWindow alloc] initWithContentRect:NSMakeRect(0, 0, 504, 370)
        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable
        backing:NSBackingStoreBuffered defer:NO];
    if (!(self = [super initWithWindow:window])) return nil;
    self.settingsDelegate = delegate;
    window.title = @"Playtime Settings";
    window.releasedWhenClosed = NO;
    window.collectionBehavior |= NSWindowCollectionBehaviorMoveToActiveSpace |
                                 NSWindowCollectionBehaviorFullScreenAuxiliary;
    window.delegate = self;
    self.stack = [NSStackView new];
    self.stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    self.stack.alignment = NSLayoutAttributeLeading;
    self.stack.spacing = 20;
    self.stack.translatesAutoresizingMaskIntoConstraints = NO;
    [window.contentView addSubview:self.stack];
    [NSLayoutConstraint activateConstraints:@[
        [self.stack.leadingAnchor constraintEqualToAnchor:window.contentView.leadingAnchor constant:22],
        [self.stack.trailingAnchor constraintEqualToAnchor:window.contentView.trailingAnchor constant:-22],
        [self.stack.topAnchor constraintEqualToAnchor:window.contentView.topAnchor constant:18],
    ]];

    self.browserName = [NSTextField labelWithString:@"Checking browser…"];
    self.browserSummary = caption();
    self.detailsButton = [NSButton buttonWithTitle:@"Details" target:self action:@selector(toggleDetails:)];
    self.browserIcon = rowIcon(@"globe", NSColor.secondaryLabelColor);
    NSView *browser = row(self.browserIcon, self.browserName, self.browserSummary, self.detailsButton);
    self.instructions = [NSTextField wrappingLabelWithString:@""];
    self.instructions.preferredMaxLayoutWidth = 410;
    self.instructions.font = [NSFont systemFontOfSize:12];
    self.address = [NSTextField labelWithString:@""];
    self.address.font = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular];
    self.address.selectable = YES;
    self.openButton = [NSButton buttonWithTitle:@"Copy Address & Open Browser" target:self
                                       action:@selector(openBrowser:)];
    NSStackView *details = [NSStackView stackViewWithViews:@[self.instructions, self.address, self.openButton]];
    details.orientation = NSUserInterfaceLayoutOrientationVertical;
    details.alignment = NSLayoutAttributeLeading;
    details.edgeInsets = NSEdgeInsetsMake(12, 18, 14, 18);
    details.spacing = 10;
    self.openButton.hidden = self.address.hidden = YES;
    self.browserDetails = details;
    section(self.stack, @"Default Browser", @"Recommended", @[browser, details],
            @"With browser media keys off, tabs won’t take over. This needs no extra permissions and lets macOS choose among the other players.");
    details.hidden = YES;

    self.playerDetail = caption();
    self.player = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.player addItemsWithTitles:players];
    for (NSInteger i = 0; i < self.player.numberOfItems; i++) [self.player itemAtIndex:i].tag = i;
    self.player.target = self;
    self.player.action = @selector(changePlayer:);
    self.player.accessibilityLabel = @"Preferred player";
    NSView *player = row(rowIcon(@"playpause.fill", NSColor.systemBlueColor), [NSTextField labelWithString:@"Preferred player"],
                         self.playerDetail, self.player);
    self.spotifyDetail = caption();
    NSButton *automation = [NSButton buttonWithTitle:@"Automation…" target:self action:@selector(openAutomation:)];
    self.spotifyRow = row(rowIcon(@"music.note", NSColor.systemGreenColor), [NSTextField labelWithString:@"Spotify"], self.spotifyDetail, automation);


    self.login = [NSSwitch new];
    self.login.target = self;
    self.login.action = @selector(toggleLogin:);
    self.login.accessibilityLabel = @"Start at login";
    self.approve = [NSButton buttonWithTitle:@"Review…" target:self action:@selector(toggleLogin:)];
    NSStackView *startup = [NSStackView stackViewWithViews:@[self.approve, self.login]];
    [startup setHuggingPriority:NSLayoutPriorityRequired forOrientation:NSLayoutConstraintOrientationHorizontal];
    self.loginDetail = caption();
    NSView *login = row(rowIcon(@"power", NSColor.secondaryLabelColor), [NSTextField labelWithString:@"Start at login"],
                        self.loginDetail, startup);

    self.routingDetail = caption();
    self.enable = [NSButton buttonWithTitle:@"Review…" target:delegate action:@selector(enableRouting:)];
    NSView *routing = row(rowIcon(@"exclamationmark.shield", NSColor.systemOrangeColor),
                          [NSTextField labelWithString:@"Control media keys directly"], self.routingDetail, self.enable);
    section(self.stack, @"Permissive Mode", @"Optional", @[routing, player, self.spotifyRow],
            @"In Permissive Mode, Playtime sends media keys to your preferred player when available, regardless of other apps’ media key settings.");
    section(self.stack, @"General", nil, @[login], nil);
    return self;
}

- (void)bringToFront {
    NSWindow *window = self.window;
    if (NSApp.hidden) [NSApp unhide:nil];
    if (window.miniaturized) [window deminiaturize:nil];
    [NSApp activate];
    [window makeKeyAndOrderFront:nil];
    // Activation is cooperative. Raise this window even if another app stays active.
    [window orderFrontRegardless];
}

- (void)refreshBrowser {
    if (self.readingBrowser) return;
    self.readingBrowser = YES;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        BrowserStatus *browser = BrowserStatus.current;
        dispatch_async(dispatch_get_main_queue(), ^{
            self.readingBrowser = NO;
            [self displayBrowser:browser];
        });
    });
}

- (void)displayBrowser:(BrowserStatus *)browser {
    if (self.browser && self.browser.state == browser.state &&
        (self.browser.url == browser.url || [self.browser.url isEqual:browser.url]) &&
        [self.browser.summary isEqual:browser.summary]) return;
    self.browser = browser;
    BOOL ready = browser.state == MediaKeysDisabled;
    BOOL needsFix = browser.state == MediaKeysEnabled;
    NSString *symbol = ready ? @"checkmark.circle.fill" : needsFix ? @"xmark.circle.fill" : @"globe";
    NSString *description = ready ? @"Browser configured" : needsFix ? @"Browser setup recommended" : nil;
    self.browserIcon.image = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:description];
    self.browserIcon.contentTintColor = ready ? NSColor.systemGreenColor :
        needsFix ? NSColor.systemRedColor : NSColor.secondaryLabelColor;
    self.browserName.stringValue = browser.name;
    self.browserSummary.stringValue = browser.summary;
    self.instructions.stringValue = browser.instructions;
    self.address.stringValue = browser.address ?: @"";
    self.openButton.hidden = self.address.hidden = !browser.address;
    self.openButton.title = @"Copy Address & Open Browser";
    [self updateDetailsButton];
    [self fitWindow];
}

- (void)updateDetailsButton {
    self.detailsButton.title = !self.browserDetails.hidden ? @"Hide Details" :
        self.browser.state == MediaKeysEnabled ? @"How to Fix" : @"Details";
}

- (void)toggleDetails:(NSButton *)sender {
    (void)sender;
    self.browserDetails.hidden = !self.browserDetails.hidden;
    [self updateDetailsButton];
    [self fitWindow];
}

- (void)openBrowser:(NSButton *)sender {
    BrowserStatus *browser = self.browser;
    if (!browser.address || !browser.url) return;
    NSPasteboard *board = NSPasteboard.generalPasteboard;
    [board clearContents];
    if (![board setString:browser.address forType:NSPasteboardTypeString]) {
        sender.title = @"Copy Failed · Select Address Above";
        return;
    }
    sender.title = @"Copied · Paste in the Address Bar";
    [NSWorkspace.sharedWorkspace openApplicationAtURL:browser.url
        configuration:NSWorkspaceOpenConfiguration.configuration
        completionHandler:^(NSRunningApplication *app, NSError *error) {
            (void)app;
            if (error) dispatch_async(dispatch_get_main_queue(), ^{
                if (browser == self.browser) sender.title = @"Copied · Open Browser Manually";
            });
        }];
}

- (void)changePlayer:(NSPopUpButton *)sender {
    [self.settingsDelegate choose:sender.selectedItem];
}

- (void)windowDidBecomeKey:(NSNotification *)notification {
    (void)notification;
    [self.settingsDelegate refreshSettings];
    [self refreshBrowser];
}

- (void)openAutomation:(id)sender {
    (void)sender;
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:
        @"x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"]];
}

- (void)toggleLogin:(id)sender {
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
        [[NSAlert alertWithError:error] beginSheetModalForWindow:self.window completionHandler:nil];
    } else if (login.status == SMAppServiceStatusRequiresApproval) {
        [SMAppService openSystemSettingsLoginItems];
    }
    [self.settingsDelegate refreshSettings];
}

- (void)updateRouting:(BOOL)active selection:(NSInteger)selection detail:(NSString *)detail
                 spotifyError:(NSString *)error {
    self.routingDetail.stringValue = active ? @"On. Playtime has broad access to apps and data."
                                             : @"Off. Enabling this can expose all your data.";
    self.enable.title = active ? @"Manage…" : @"Review…";
    self.enable.accessibilityLabel = active ? @"Manage Permissive Mode access" : @"Review Permissive Mode permissions";
    [self.player selectItemAtIndex:selection];
    self.playerDetail.stringValue = detail;
    self.spotifyDetail.stringValue = error ?: @"";
    self.spotifyRow.hidden = !error;

    BOOL managed = [NSProcessInfo.processInfo.arguments containsObject:@"--managed-login"];
    SMAppServiceStatus status = managed ? SMAppServiceStatusEnabled : SMAppService.mainAppService.status;
    BOOL approval = status == SMAppServiceStatusRequiresApproval;
    self.login.enabled = !managed;
    self.login.state = status == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    self.login.hidden = approval;
    self.approve.hidden = !approval;
    self.loginDetail.stringValue = managed ? @"Managed by your login agent." :
        approval ? @"Approve Playtime in System Settings." : @"Open Playtime when you sign in.";

    [self fitWindow];
}

- (void)fitWindow {
    [self.window.contentView layoutSubtreeIfNeeded];
    NSSize size = NSMakeSize(504, ceil(self.stack.fittingSize.height) + 40);
    if (!NSEqualSizes(self.window.contentView.frame.size, size)) [self.window setContentSize:size];
}
@end
