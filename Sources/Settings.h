#import <Cocoa/Cocoa.h>

typedef NS_ENUM(NSInteger, PlaytimeState) {
    PlaytimeOff, LimitedPermissions, Permissive
};

@protocol SettingsDelegate <NSObject>
- (void)refreshSettings;
- (void)choose:(NSMenuItem *)item;
- (void)togglePlaytime:(id)sender;
- (void)enableRouting:(id)sender;
@end

@interface Settings : NSWindowController <NSWindowDelegate>
- (instancetype)initWithDelegate:(id<SettingsDelegate>)delegate players:(NSArray<NSString *> *)players;
- (void)bringToFront;
- (void)refreshBrowser;
- (void)updateRouting:(PlaytimeState)state selection:(NSInteger)selection detail:(NSString *)detail
                 spotifyError:(NSString *)error;
@end
