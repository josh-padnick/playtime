// Exercise AppKit controls offscreen. No event tap, login changes or real players.
#import "../Sources/Settings.h"
#import "../Sources/BrowserStatus.h"
#include <assert.h>

@interface Settings (Testing)
@property(nonatomic, readonly) NSView *limitedLabel, *permissiveLabel, *browserBox, *offBox;
@property(nonatomic, readonly) NSImageView *browserIcon;
@property(nonatomic, readonly) NSTextField *browserSummary;
- (void)displayBrowser:(BrowserStatus *)browser;
- (void)toggleDetails:(NSButton *)sender;
- (void)openBrowser:(NSButton *)sender;
@end

@interface TestDelegate : NSObject <SettingsDelegate>
@property(nonatomic) NSInteger selection;
@end

@implementation TestDelegate
- (void)choose:(NSMenuItem *)item { self.selection = item.tag; }
- (void)refreshSettings {}
- (void)togglePlaytime:(id)sender { (void)sender; assert(false); }
- (void)enableRouting:(id)sender { (void)sender; assert(false); }
@end

static id findControl(NSView *view, Class type, SEL action) {
    if (view.hidden) return nil;
    if ([view isKindOfClass:type] && (!action || [(NSControl *)view action] == action)) return view;
    for (NSView *child in view.subviews) {
        id match = findControl(child, type, action);
        if (match) return match;
    }
    return nil;
}

static BOOL showsText(NSView *view, NSString *text) {
    if (view.hidden) return NO;
    if ([view isKindOfClass:NSTextField.class] && [[(NSTextField *)view stringValue] isEqual:text]) return YES;
    for (NSView *child in view.subviews) if (showsText(child, text)) return YES;
    return NO;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        TestDelegate *delegate = [TestDelegate new];
        Settings *settings = [[Settings alloc] initWithDelegate:delegate
            players:@[@"Use Default Priorities", @"cliamp", @"Spotify", @"macOS Now Playing"]];
        NSView *content = settings.window.contentView;
        [settings updateRouting:LimitedPermissions selection:1 detail:@"Saved for Permissive Mode."
                 spotifyError:nil];
        [content layoutSubtreeIfNeeded];
        CGFloat height = content.frame.size.height;
        assert(showsText(content, @"Limited Permissions Mode"));
        assert(showsText(content, @"Permissive Mode"));
        assert(showsText(content, @"Default priorities"));
        assert(showsText(content, @"cliamp → Spotify → macOS Now Playing"));
        assert(!settings.limitedLabel.hidden && settings.permissiveLabel.hidden);
        assert(!settings.browserBox.hidden && settings.offBox.hidden);
        NSButton *enable = findControl(content, NSButton.class, @selector(enableRouting:));
        assert(enable.target == delegate && [enable.title isEqualToString:@"Review Access…"]);
        NSPopUpButton *player = findControl(content, NSPopUpButton.class, NULL);
        assert(player.enabled && player.indexOfSelectedItem == 1);
        NSSwitch *login = findControl(content, NSSwitch.class, NULL);
        assert(!login.enabled && login.state == NSControlStateValueOn);
        [player selectItemAtIndex:2];
        assert([player sendAction:player.action to:player.target] && delegate.selection == 2);

        NSURL *url = [NSURL fileURLWithPath:@"/Applications/Brave Browser.app"];
        [settings displayBrowser:[BrowserStatus statusForURL:url identifier:@"com.brave.Browser"
                                                      state:MediaKeysDisabled]];
        NSButton *details = findControl(content, NSButton.class, @selector(toggleDetails:));
        assert([settings.browserIcon.contentTintColor isEqual:NSColor.systemGreenColor]);
        assert(settings.browserIcon.image && [details.title isEqualToString:@"Details"]);
        [settings displayBrowser:[BrowserStatus statusForURL:url identifier:@"com.brave.Browser"
                                                      state:MediaKeysEnabled]];
        assert([details.title isEqualToString:@"How to Fix"]);
        assert(settings.browserIcon.image && [settings.browserIcon.contentTintColor isEqual:NSColor.systemRedColor]);
        assert([details sendAction:details.action to:details.target]);
        [content layoutSubtreeIfNeeded];
        assert(content.frame.size.height > height);
        assert(findControl(content, NSButton.class, @selector(openBrowser:)));
        for (NSNumber *state in @[@(MediaKeysDefault), @(MediaKeysConflict), @(MediaKeysUnknown), @(MediaKeysClosed)]) {
            [settings displayBrowser:[BrowserStatus statusForURL:url identifier:@"com.brave.Browser"
                                                          state:state.integerValue]];
            assert([details.title isEqualToString:@"Hide Details"]);
            assert([settings.browserIcon.contentTintColor isEqual:NSColor.secondaryLabelColor]);
            [content layoutSubtreeIfNeeded];
            assert(settings.browserSummary.fittingSize.width <= settings.browserSummary.frame.size.width + 1);
        }
        [settings displayBrowser:[BrowserStatus statusForURL:[NSURL fileURLWithPath:@"/Applications/Safari.app"]
                                                 identifier:@"com.apple.Safari" state:MediaKeysUnknown]];
        assert(!findControl(content, NSButton.class, @selector(openBrowser:)));
        assert([details sendAction:details.action to:details.target]);

        assert([details.title isEqualToString:@"Details"]);
        [settings updateRouting:Permissive selection:0 detail:@"cliamp → Spotify → macOS Now Playing"
                 spotifyError:@"Allow Spotify in Automation…"];
        [content layoutSubtreeIfNeeded];
        CGFloat spotifyHeight = content.frame.size.height;
        assert(settings.limitedLabel.hidden && !settings.permissiveLabel.hidden);
        assert(settings.browserBox.hidden && settings.offBox.hidden);
        assert([enable.title isEqualToString:@"Manage Access…"]);
        assert(player.enabled && player.indexOfSelectedItem == 0);
        [player selectItemAtIndex:3];
        assert([player sendAction:player.action to:player.target]);
        assert(delegate.selection == 3);
        [settings updateRouting:Permissive selection:3 detail:@"Use the system’s Now Playing app."
                 spotifyError:nil];
        [content layoutSubtreeIfNeeded];
        assert(content.frame.size.height < spotifyHeight);
        [settings updateRouting:PlaytimeOff selection:3 detail:@"" spotifyError:nil];
        assert(settings.limitedLabel.hidden && settings.permissiveLabel.hidden);
        assert(!settings.offBox.hidden && settings.browserBox.hidden);
        assert(showsText(content, @"Playtime is off") && !showsText(content, @"Active"));
        assert(findControl(content, NSButton.class, @selector(togglePlaytime:)));
        assert(!findControl(content, NSButton.class, @selector(enableRouting:)));
        [settings updateRouting:LimitedPermissions selection:1 detail:@"Saved for Permissive Mode." spotifyError:nil];
        [content layoutSubtreeIfNeeded];
        assert(!settings.limitedLabel.hidden && settings.permissiveLabel.hidden);
        assert(content.frame.size.height == height);

        NSWindow *window = settings.window;
        NSWindow *cover = [[NSWindow alloc] initWithContentRect:NSMakeRect(-12000, -12000, 550, 460)
            styleMask:NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
        [window setFrameOrigin:NSMakePoint(-12000, -12000)];
        [settings bringToFront];
        [cover orderFrontRegardless];
        assert([NSApp.orderedWindows indexOfObject:cover] < [NSApp.orderedWindows indexOfObject:window]);
        [settings bringToFront];
        assert(window == settings.window && window.level == NSNormalWindowLevel);
        assert([NSApp.orderedWindows indexOfObject:window] < [NSApp.orderedWindows indexOfObject:cover]);
        [cover orderOut:nil];
        [window performClose:nil];
    }
    return 0;
}
