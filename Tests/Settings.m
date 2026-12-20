// Exercise AppKit controls offscreen. No event tap, login changes or real players.
#import "../Sources/Settings.h"
#include <assert.h>

@interface TestDelegate : NSObject <SettingsDelegate>
@property(nonatomic) NSInteger selection;
@end

@implementation TestDelegate
- (void)choose:(NSMenuItem *)item { self.selection = item.tag; }
- (void)refreshSettings {}
- (void)enableRouting:(id)sender { (void)sender; assert(false); }
- (void)reviewBrave:(id)sender { (void)sender; assert(false); }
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
            players:@[@"Automatic", @"cliamp", @"Spotify", @"Browser / macOS"]];
        NSView *content = settings.window.contentView;
        [settings updateRouting:NO selection:1 detail:@"Enable priority routing to choose a player."
                 braveAvailable:NO spotifyError:nil];
        [content layoutSubtreeIfNeeded];
        CGFloat height = content.frame.size.height;
        NSButton *enable = findControl(content, NSButton.class, @selector(enableRouting:));
        assert(enable.target == delegate && [enable.title isEqualToString:@"Enable…"]);
        NSPopUpButton *player = findControl(content, NSPopUpButton.class, NULL);
        assert(!player.enabled && player.indexOfSelectedItem == 1);
        NSSwitch *login = findControl(content, NSSwitch.class, NULL);
        assert(!login.enabled && login.state == NSControlStateValueOn);
        assert(!findControl(content, NSButton.class, @selector(reviewBrave:)));

        [settings updateRouting:YES selection:0 detail:@"cliamp → Spotify → Browser / macOS"
                 braveAvailable:YES spotifyError:@"Allow Spotify in Automation…"];
        [content layoutSubtreeIfNeeded];
        assert(content.frame.size.height > height);
        assert([enable.title isEqualToString:@"Manage…"]);
        NSButton *check = findControl(content, NSButton.class, @selector(reviewBrave:));
        assert(check.target == delegate);
        assert(player.enabled && player.indexOfSelectedItem == 0);
        [player selectItemAtIndex:3];
        assert([player sendAction:player.action to:player.target]);
        assert(delegate.selection == 3);
        [settings updateRouting:YES selection:3 detail:@"Use the system’s Now Playing app."
                 braveAvailable:NO spotifyError:nil];
        [content layoutSubtreeIfNeeded];
        assert(content.frame.size.height == height);
    }
    return 0;
}
