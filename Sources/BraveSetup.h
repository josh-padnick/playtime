#import <Cocoa/Cocoa.h>

typedef NS_ENUM(NSInteger, BraveState) {
    BraveMissing, BraveInstalled, BraveOpen, BraveIdle, BravePlaying
};

@interface BraveSetup : NSObject <NSWindowDelegate>
+ (BraveState)detectBrave;
+ (NSString *)summary:(BraveState)state player:(NSString *)player;
+ (BOOL)outputChangedFrom:(BraveState)initial to:(BraveState)current;
- (void)showForPlayer:(NSString *)player;
@end
