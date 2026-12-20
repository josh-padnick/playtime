#import <Cocoa/Cocoa.h>

@protocol SettingsDelegate <NSObject>
- (void)refreshSettings;
- (void)choose:(NSMenuItem *)item;
- (void)enableRouting:(id)sender;
- (void)reviewBrave:(id)sender;
@end

@interface Settings : NSWindowController <NSWindowDelegate>
- (instancetype)initWithDelegate:(id<SettingsDelegate>)delegate players:(NSArray<NSString *> *)players;
- (void)updateRouting:(BOOL)active selection:(NSInteger)selection detail:(NSString *)detail
       braveAvailable:(BOOL)brave spotifyError:(NSString *)error;
@end
