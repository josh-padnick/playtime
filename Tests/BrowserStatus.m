#import "../Sources/BrowserStatus.h"
#include <assert.h>

// Use synthetic process records only, including padding and a misleading
// environment entry after the last argument.
static NSData *arguments(NSString *type, NSString *flags) {
    int argc = 3;
    NSMutableData *data = [NSMutableData dataWithBytes:&argc length:sizeof(argc)];
    for (NSString *field in @[@"/helper", @"", @"/helper", type, flags,
                              @"--enable-features=HardwareMediaKeyHandling"]) {
        [data appendBytes:field.UTF8String length:strlen(field.UTF8String) + 1];
    }
    return data;
}

static BrowserStatus *browser(NSString *identifier, MediaKeyState state) {
    return [BrowserStatus statusForURL:[NSURL fileURLWithPath:@"/Applications/Browser.app"]
                           identifier:identifier state:state];
}

int main(void) {
    @autoreleasepool {
        NSData *empty = arguments(@"--type=gpu-process", @"--disable-features=HardwareMediaKeyHandlingOther");
        NSData *off = arguments(@"--type=utility", @"--disable-features=Foo,HardwareMediaKeyHandling,Bar");
        NSData *on = arguments(@"--type=utility", @"--enable-features=HardwareMediaKeyHandling<Trial");
        NSData *tab = arguments(@"--type=renderer", @"--enable-features=HardwareMediaKeyHandling");
        assert([BrowserStatus stateFromArguments:empty previous:MediaKeysUnknown] == MediaKeysDefault);
        assert([BrowserStatus stateFromArguments:off previous:MediaKeysDefault] == MediaKeysDisabled);
        assert([BrowserStatus stateFromArguments:empty previous:MediaKeysDisabled] == MediaKeysDisabled);
        assert([BrowserStatus stateFromArguments:on previous:MediaKeysUnknown] == MediaKeysEnabled);
        assert([BrowserStatus stateFromArguments:on previous:MediaKeysDisabled] == MediaKeysConflict);
        assert([BrowserStatus stateFromArguments:off previous:MediaKeysEnabled] == MediaKeysConflict);
        assert([BrowserStatus stateFromArguments:tab previous:MediaKeysUnknown] == MediaKeysUnknown);
        assert([BrowserStatus stateFromArguments:[off subdataWithRange:NSMakeRange(0, 27)]
                                        previous:MediaKeysUnknown] == MediaKeysUnknown);
        BrowserStatus *ready = browser(@"com.brave.Browser", MediaKeysDisabled);
        assert(ready.state == MediaKeysDisabled && [ready.summary containsString:@"disabled"]);
        BrowserStatus *fix = browser(@"com.brave.Browser", MediaKeysEnabled);
        assert(fix.state == MediaKeysEnabled && [fix.instructions containsString:@"Disabled"]);
        assert([fix.instructions containsString:@"Relaunch"]);
        assert([fix.address isEqualToString:@"brave://flags/#hardware-media-key-handling"]);
        assert(browser(@"unknown", MediaKeysDisabled).state == MediaKeysUnknown);
        assert([browser(@"com.google.Chrome", MediaKeysEnabled).address hasPrefix:@"chrome://"]);
        assert([browser(@"com.microsoft.edgemac", MediaKeysClosed).address hasPrefix:@"edge://"]);
        assert([browser(@"org.mozilla.firefox", MediaKeysUnknown).address hasPrefix:@"about:preferences"]);
        assert(!browser(@"com.apple.Safari", MediaKeysUnknown).address);
        assert(!browser(@"unknown", MediaKeysUnknown).address);
    }
    return 0;
}
