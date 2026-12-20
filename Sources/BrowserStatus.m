#import "BrowserStatus.h"
#include <libproc.h>
#include <sys/sysctl.h>

// Only use browser-specific URLs for known Chromium browsers.
static NSString *flagsScheme(NSString *identifier) {
    NSDictionary *schemes = @{
        @"com.brave.Browser": @"brave", @"com.brave.Browser.beta": @"brave",
        @"com.brave.Browser.nightly": @"brave", @"com.google.Chrome": @"chrome",
        @"com.google.Chrome.beta": @"chrome", @"com.google.Chrome.canary": @"chrome",
        @"org.chromium.Chromium": @"chrome", @"com.microsoft.edgemac": @"edge",
        @"com.vivaldi.Vivaldi": @"vivaldi", @"com.operasoftware.Opera": @"opera",
        @"company.thebrowser.Browser": @"arc"
    };
    return identifier ? schemes[identifier] : nil;
}

// Chromium passes the effective feature overrides to its helpers on launch.
// Restrict inspection to the default browser’s non-renderer children. Never read its profile.
static MediaKeyState runningState(NSRunningApplication *browser) {
    pid_t parent = browser.processIdentifier;
    NSString *bundle = browser.bundleURL.path;
    if (parent <= 0 || !bundle.length) return MediaKeysUnknown;
    NSString *prefix = [bundle stringByAppendingString:@"/Contents/Frameworks/"];
    pid_t children[512];
    int bytes = proc_listpids(PROC_PPID_ONLY, parent, children, sizeof(children));
    if (bytes <= 0) return MediaKeysUnknown;
    int maxBytes = 0, limit[] = { CTL_KERN, KERN_ARGMAX };
    size_t size = sizeof(maxBytes);
    if (sysctl(limit, 2, &maxBytes, &size, NULL, 0) || maxBytes <= 0 || maxBytes > 4 * 1024 * 1024)
        return MediaKeysUnknown;
    MediaKeyState result = MediaKeysUnknown;
    NSMutableData *data = [NSMutableData dataWithLength:maxBytes];
    for (size_t i = 0; i < MIN((size_t)bytes, sizeof(children)) / sizeof(pid_t); i++) {
        char path[PROC_PIDPATHINFO_MAXSIZE];
        if (proc_pidpath(children[i], path, sizeof(path)) <= 0) continue;
        NSString *executable = [NSString stringWithUTF8String:path];
        if (![executable hasPrefix:prefix] ||
            ![executable.lastPathComponent containsString:@" Helper"] ||
            [executable.lastPathComponent containsString:@"Renderer"]) continue;
        int query[] = { CTL_KERN, KERN_PROCARGS2, children[i] };
        size = data.length;
        if (sysctl(query, 3, data.mutableBytes, &size, NULL, 0)) continue;
        NSData *arguments = [NSData dataWithBytesNoCopy:data.mutableBytes length:size freeWhenDone:NO];
        result = [BrowserStatus stateFromArguments:arguments previous:result];
        [data resetBytesInRange:NSMakeRange(0, size)];
        if (result == MediaKeysConflict) break;
    }
    return result;
}

static BOOL includesMediaKeys(const char *features) {
    const char *name = "HardwareMediaKeyHandling";
    while (*features) {
        size_t length = strcspn(features, ",");
        if (strcspn(features, ",<:") == strlen(name) && !strncmp(features, name, strlen(name))) return YES;
        features += length;
        if (*features) features++;
    }
    return NO;
}

@implementation BrowserStatus

// KERN_PROCARGS2 starts with argc, the executable path and padding. Stop at
// argc so environment variables cannot be mistaken for browser switches.
+ (MediaKeyState)stateFromArguments:(NSData *)data previous:(MediaKeyState)previous {
    int argc;
    if (data.length <= sizeof(argc)) return previous;
    [data getBytes:&argc length:sizeof(argc)];
    const char *end = (const char *)data.bytes + data.length;
    const char *arg = (const char *)data.bytes + sizeof(argc);
    arg = memchr(arg, 0, end - arg);
    if (!arg) return previous;
    while (arg < end && !*arg) arg++;
    BOOL helper = NO, enabled = previous == MediaKeysEnabled, disabled = previous == MediaKeysDisabled;
    const char on[] = "--enable-features=", off[] = "--disable-features=";
    for (int i = 0; i < argc; i++) {
        const char *next = memchr(arg, 0, end - arg);
        if (!next) return previous;
        if (!strcmp(arg, "--type=gpu-process") || !strcmp(arg, "--type=utility")) helper = YES;
        if (!strncmp(arg, on, strlen(on))) enabled |= includesMediaKeys(arg + strlen(on));
        if (!strncmp(arg, off, strlen(off))) disabled |= includesMediaKeys(arg + strlen(off));
        arg = next + 1;
    }
    if (!helper || previous == MediaKeysConflict) return previous;
    if (enabled && disabled) return MediaKeysConflict;
    return disabled ? MediaKeysDisabled : enabled ? MediaKeysEnabled : MediaKeysDefault;
}

+ (instancetype)current {
    NSURL *url = [NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:[NSURL URLWithString:@"https://example.com"]];
    NSString *identifier = url ? [NSBundle bundleWithURL:url].bundleIdentifier : nil;
    MediaKeyState state = MediaKeysUnknown;
    if (flagsScheme(identifier)) {
        NSRunningApplication *browser = [NSRunningApplication runningApplicationsWithBundleIdentifier:identifier].firstObject;
        state = browser ? runningState(browser) : MediaKeysClosed;
    }
    return [self statusForURL:url identifier:identifier state:state];
}

+ (instancetype)statusForURL:(NSURL *)url identifier:(NSString *)identifier state:(MediaKeyState)state {
    BrowserStatus *status = [BrowserStatus new];
    status->_url = url;
    status->_name = url.lastPathComponent.stringByDeletingPathExtension ?: @"No default browser";
    NSString *scheme = flagsScheme(identifier);
    if (scheme) {
        status->_address = [scheme stringByAppendingString:@"://flags/#hardware-media-key-handling"];
        switch (state) {
            case MediaKeysDisabled: status->_summary = @"Hardware media keys are disabled."; break;
            case MediaKeysEnabled: status->_summary = @"Hardware media keys are enabled."; break;
            case MediaKeysDefault: status->_summary = @"No explicit media key override detected."; break;
            case MediaKeysClosed: status->_summary = @"Open the browser to see its live setting."; break;
            case MediaKeysConflict:
            case MediaKeysUnknown: status->_summary = @"Live setting unavailable. Check the flag."; break;
        }
        status->_instructions = state == MediaKeysDisabled
            ? @"This browser has media key handling turned off. macOS still chooses among other players. To undo, paste the address below into the browser, set Hardware Media Key Handling to Default, then relaunch."
            : @"To keep tabs from taking over, paste this address into the browser. Set Hardware Media Key Handling to Disabled if available, then relaunch. This affects all tabs and requires no extra permissions.";
    } else if ([identifier hasPrefix:@"org.mozilla.firefox"]) {
        status->_address = @"about:preferences#general";
        status->_summary = @"Check playback controls in Firefox Settings.";
        status->_instructions = @"Open Firefox Settings and search for “Control media”. Uncheck “Control media via keyboard, headset, or virtual interface”. Playtime can’t read this setting directly.";
    } else if ([identifier isEqualToString:@"com.apple.Safari"] ||
               [identifier isEqualToString:@"com.apple.SafariTechnologyPreview"]) {
        status->_summary = @"Safari uses macOS Now Playing.";
        status->_instructions = @"Safari tabs can respond to media keys through Now Playing. Close the media tab and start playback in your music app to switch back. Playtime can’t read a separate Safari media key setting.";
    } else {
        status->_summary = url ? @"Live media key status unavailable." : @"Choose a default browser in System Settings.";
        status->_instructions = @"Check your browser’s settings for hardware media keys. If there’s no switch, close the media tab and start playback in your music app.";
    }
    return status;
}
@end
