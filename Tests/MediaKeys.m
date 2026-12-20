// Exercise the real event filter with a disposable cliamp socket. Never post
// system events, request permissions, or control the user's media players.
#define main playtimeMain
#import "../Sources/main.m"
#undef main
#include <assert.h>

static bool handled(int code, int state) {
    NSEvent *key = [NSEvent otherEventWithType:NSEventTypeSystemDefined location:NSZeroPoint
        modifierFlags:state timestamp:0 windowNumber:0 context:nil subtype:NX_SUBTYPE_AUX_CONTROL_BUTTONS
        data1:(code << 16) | state data2:-1];
    assert(key.CGEvent);
    return filter(NULL, NX_SYSDEFINED, key.CGEvent, NULL) == NULL;
}

static void checkPress(int listener, int code, NSString *expected) {
    assert(handled(code, NX_KEYDOWN << 8));
    assert(handled(code, (NX_KEYDOWN << 8) | 1));
    assert(handled(code, NX_KEYUP << 8));
    int fd = accept(listener, NULL, NULL);
    assert(fd >= 0);
    char bytes[512];
    ssize_t n = read(fd, bytes, sizeof(bytes));
    assert(n > 0 && bytes[n-1] == '\n');
    NSData *line = [NSData dataWithBytes:bytes length:n];
    NSDictionary *request = [NSJSONSerialization JSONObjectWithData:line options:0 error:NULL];
    assert([request[@"version"] isEqual:@2]);
    assert([request[@"method"] isEqual:@"operation.submit"]);
    assert([request[@"operation"] isEqual:expected]);
    close(fd);
}

// Exercise the real menu action without ever attaching to the desktop.
@interface MenuTestApp : Playtime
@end
@implementation MenuTestApp
- (void)installTap:(NSTimer *)timer { (void)timer; }
@end

static void checkMenu(Playtime *app, NSMenu *menu, PlaytimeState state) {
    [app populateMenu:menu state:state];
    NSInteger index = 0;
    NSMenuItem *power = [menu itemAtIndex:index++];
    assert(power.action == @selector(togglePlaytime:) && power.target == app);
    assert([power.title isEqualToString:@"Turn Playtime Off"]);
    assert([power.subtitle containsString:state == Permissive ? @"Permissive Mode" : @"Limited Permissions Mode"]);
    assert([menu itemAtIndex:index++].separatorItem);
    assert([[menu itemAtIndex:index++].title isEqualToString:@"Preferred Player"]);
    for (Mode choice = Automatic; choice <= Browser; choice++) {
        NSMenuItem *item = [menu itemAtIndex:index++];
        assert(item.action == @selector(choose:) && item.target == app && item.tag == choice);
        assert((item.state == NSControlStateValueOn) == (choice == mode));
        assert((item.subtitle.length > 0) == (state == LimitedPermissions && choice == mode && mode != Browser));
        if (item.subtitle.length) assert([item.subtitle containsString:@"Saved for Permissive Mode"]);
        if (choice == Automatic) {
            assert([item.title isEqualToString:@"Use Default Priorities"]);
            assert([menu itemAtIndex:index++].separatorItem);
        }
    }
    assert([menu itemAtIndex:index++].separatorItem);
    NSMenuItem *settings = [menu itemAtIndex:index++];
    assert(settings.action == @selector(settings:) && [settings.keyEquivalent isEqualToString:@","]);
    assert(!settings.subtitle.length);
    assert([menu itemAtIndex:index++].separatorItem);
    NSMenuItem *quit = [menu itemAtIndex:index++];
    assert(quit.action == @selector(terminate:) && [quit.keyEquivalent isEqualToString:@"q"]);
    assert(index == menu.numberOfItems);
    assert([menu indexOfItemWithTarget:app andAction:@selector(enableRouting:)] == -1);
}

int main(void) {
    @autoreleasepool {
        // The test runs in a temporary directory and never opens the real socket.
        strlcpy(address.sun_path, "./cliamp.sock", sizeof(address.sun_path));
        int listener = socket(AF_UNIX, SOCK_STREAM, 0);
        assert(listener >= 0 && fcntl(listener, F_SETFL, O_NONBLOCK) == 0);
        assert(bind(listener, (struct sockaddr *)&address, sizeof(address)) == 0);
        assert(listen(listener, 5) == 0);
        assert(!signedBySpotify(getpid()));
        // A preference can be saved even when macOS still controls the keys.
        assert(!listening());
        mode = Cliamp;
        Playtime *app = [MenuTestApp new];
        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Playtime"];
        assert(chmod(address.sun_path, 0600) == 0);
        [app menuNeedsUpdate:menu];
        assert([menu itemWithTitle:@"cliamp"].state == NSControlStateValueOn);
        for (mode = Automatic; mode <= Browser; mode++) {
            checkMenu(app, menu, LimitedPermissions);
            checkMenu(app, menu, Permissive);
        }
        mode = Cliamp;
        [app menuNeedsUpdate:menu];
        [app togglePlaytime:[menu itemAtIndex:0]];
        assert(currentState() == PlaytimeOff && !listening());
        assert([NSUserDefaults.standardUserDefaults boolForKey:@"switchedOff"]);
        [app menuNeedsUpdate:menu];
        assert([[menu itemAtIndex:0].title isEqualToString:@"Turn Playtime On"]);
        assert([menu indexOfItemWithTarget:app andAction:@selector(choose:)] == -1);
        assert([menu indexOfItemWithTarget:app andAction:@selector(settings:)] >= 0);
        assert(!handled(NX_KEYTYPE_PLAY, NX_KEYDOWN << 8));
        assert(accept(listener, NULL, NULL) < 0 && errno == EAGAIN);
        [app togglePlaytime:[menu itemAtIndex:0]];
        assert(![NSUserDefaults.standardUserDefaults boolForKey:@"switchedOff"]);
        assert(currentState() == LimitedPermissions && mode == Cliamp);
        checkMenu(app, menu, LimitedPermissions);
        assert(chmod(address.sun_path, 0666) == 0);
        [app menuNeedsUpdate:menu];
        assert([menu itemWithTitle:@"cliamp (not running)"].state == NSControlStateValueOn);
        assert(!handled(NX_KEYTYPE_PLAY, NX_KEYDOWN << 8));
        assert(chmod(address.sun_path, 0600) == 0);
        assert(rename("./cliamp.sock", "./other.sock") == 0);
        assert(symlink("./other.sock", "./cliamp.sock") == 0);
        assert(!handled(NX_KEYTYPE_PLAY, NX_KEYDOWN << 8));
        assert(unlink("./cliamp.sock") == 0);
        assert(rename("./other.sock", "./cliamp.sock") == 0);
        mode = Automatic;
        checkPress(listener, NX_KEYTYPE_PLAY, @"toggle");
        mode = Cliamp;
        checkPress(listener, NX_KEYTYPE_PLAY, @"toggle");
        checkPress(listener, NX_KEYTYPE_FAST, @"next");
        checkPress(listener, NX_KEYTYPE_REWIND, @"prev");
        checkPress(listener, NX_KEYTYPE_NEXT, @"next");
        checkPress(listener, NX_KEYTYPE_PREVIOUS, @"prev");
        assert(!handled(NX_KEYTYPE_SOUND_UP, NX_KEYDOWN << 8));
        assert(!handled(NX_KEYTYPE_SOUND_DOWN, NX_KEYDOWN << 8));
        assert(!handled(NX_KEYTYPE_MUTE, NX_KEYDOWN << 8));
        mode = Browser;
        assert(!handled(NX_KEYTYPE_PLAY, NX_KEYDOWN << 8));
        assert(accept(listener, NULL, NULL) < 0 && errno == EAGAIN);
        close(listener);
        mode = Cliamp;
        assert(!handled(NX_KEYTYPE_PLAY, NX_KEYDOWN << 8));
        unlink(address.sun_path);
    }
    return 0;
}
