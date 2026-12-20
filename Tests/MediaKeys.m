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

static void checkBraveSetup(void) {
    assert([BraveSetup outputChangedFrom:BraveIdle to:BravePlaying]);
    assert([BraveSetup outputChangedFrom:BravePlaying to:BraveIdle]);
    for (BraveState state = BraveMissing; state <= BravePlaying; state++) {
        assert(![BraveSetup outputChangedFrom:state to:state]);
        assert(![BraveSetup outputChangedFrom:state to:BraveOpen]);
        assert(![BraveSetup outputChangedFrom:BraveOpen to:state]);
    }
    assert([[BraveSetup summary:BraveInstalled player:nil] isEqualToString:@"Brave is installed"]);
    assert([[BraveSetup summary:BraveOpen player:@"cliamp"] isEqualToString:@"Brave and cliamp are both open"]);
    assert([[BraveSetup summary:BraveOpen player:nil] isEqualToString:@"Brave is running"]);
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
        // Even with a valid socket and a saved choice, an inactive tap must
        // never show a player as controlling the keyboard.
        assert(!listening());
        mode = Cliamp;
        Playtime *app = [Playtime new];
        NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Playtime"];
        assert(chmod(address.sun_path, 0600) == 0);
        checkBraveSetup();
        [app menuNeedsUpdate:menu];
        assert(menu.numberOfItems == 4);
        assert([[menu itemWithTitle:@"Settings…"].keyEquivalent isEqualToString:@","]);
        assert([menu indexOfItemWithTarget:app andAction:@selector(reviewBrave:)] == -1);
        assert([menu indexOfItemWithTarget:app andAction:@selector(settings:)] >= 0);
        assert([menu indexOfItemWithTarget:app andAction:@selector(choose:)] == -1);
        assert(![menu itemWithTitle:@"cliamp"]);
        [app populateMenu:menu active:YES];
        assert(menu.numberOfItems == 7);
        for (Mode choice = Automatic; choice <= Browser; choice++) {
            NSMenuItem *item = [menu itemAtIndex:choice];
            assert(item.action == @selector(choose:) && item.target == app && item.tag == choice);
            assert((item.state == NSControlStateValueOn) == (choice == mode));
        }
        assert([menu itemAtIndex:4].separatorItem);
        assert([menu itemAtIndex:5].action == @selector(settings:));
        assert([menu itemAtIndex:6].action == @selector(terminate:));
        assert(chmod(address.sun_path, 0666) == 0);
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
