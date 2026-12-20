// Exercise AppKit controls offscreen. No event tap, login changes or real players.
#import "../Sources/Settings.h"
#import "../Sources/BrowserStatus.h"
#include <assert.h>

@interface Settings (Testing)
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

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        TestDelegate *delegate = [TestDelegate new];
        Settings *settings = [[Settings alloc] initWithDelegate:delegate
            players:@[@"Use Priority Order", @"cliamp", @"Spotify", @"macOS Now Playing"]];
        NSView *content = settings.window.contentView;
        [settings updateRouting:NO selection:1 detail:@"Only used when Permissive Mode is on."
                 spotifyError:nil];
        [content layoutSubtreeIfNeeded];
        CGFloat height = content.frame.size.height;
        NSButton *enable = findControl(content, NSButton.class, @selector(enableRouting:));
        assert(enable.target == delegate && [enable.title isEqualToString:@"Review…"]);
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
        [settings updateRouting:YES selection:0 detail:@"cliamp → Spotify → macOS Now Playing"
                 spotifyError:@"Allow Spotify in Automation…"];
        [content layoutSubtreeIfNeeded];
        assert(content.frame.size.height > height);
        assert([enable.title isEqualToString:@"Manage…"]);
        assert(player.enabled && player.indexOfSelectedItem == 0);
        [player selectItemAtIndex:3];
        assert([player sendAction:player.action to:player.target]);
        assert(delegate.selection == 3);
        [settings updateRouting:YES selection:3 detail:@"Use the system’s Now Playing app."
                 spotifyError:nil];
        [content layoutSubtreeIfNeeded];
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
