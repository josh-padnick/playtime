#import <Cocoa/Cocoa.h>

@protocol SettingsDelegate <NSObject>
- (void)refreshSettings;
- (void)choose:(NSMenuItem *)item;
- (void)enableRouting:(id)sender;
@end

@interface Settings : NSWindowController <NSWindowDelegate>
- (instancetype)initWithDelegate:(id<SettingsDelegate>)delegate players:(NSArray<NSString *> *)players;
- (void)bringToFront;
- (void)refreshBrowser;
- (void)updateRouting:(BOOL)active selection:(NSInteger)selection detail:(NSString *)detail
                 spotifyError:(NSString *)error;
@end
