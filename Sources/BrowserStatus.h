#import <Cocoa/Cocoa.h>

typedef NS_ENUM(NSInteger, MediaKeyState) {
    MediaKeysUnknown, MediaKeysClosed, MediaKeysDefault, MediaKeysEnabled, MediaKeysDisabled, MediaKeysConflict
};

@interface BrowserStatus : NSObject
@property(nonatomic, readonly) MediaKeyState state;
@property(nonatomic, readonly) NSURL *url;
@property(nonatomic, readonly) NSString *name;
@property(nonatomic, readonly) NSString *summary;
@property(nonatomic, readonly) NSString *instructions;
@property(nonatomic, readonly) NSString *address;
+ (instancetype)current;
+ (instancetype)statusForURL:(NSURL *)url identifier:(NSString *)identifier state:(MediaKeyState)state;
+ (MediaKeyState)stateFromArguments:(NSData *)data previous:(MediaKeyState)previous;
@end
