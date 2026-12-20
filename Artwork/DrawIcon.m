// Generate the macOS icon family using only the system drawing frameworks.
#import <Cocoa/Cocoa.h>

static NSColor *rgb(unsigned value) {
    return [NSColor colorWithSRGBRed:(value >> 16) / 255.0 green:((value >> 8) & 255) / 255.0
                               blue:(value & 255) / 255.0 alpha:1.0];
}

static NSBezierPath *rounded(NSRect rect, CGFloat radius) {
    return [NSBezierPath bezierPathWithRoundedRect:rect xRadius:radius yRadius:radius];
}

static void gradient(NSBezierPath *path, unsigned top, unsigned bottom, CGFloat angle) {
    NSGradient *fill = [[NSGradient alloc] initWithStartingColor:rgb(top) endingColor:rgb(bottom)];
    [fill drawInBezierPath:path angle:angle];
}

static void drawShadow(NSBezierPath *path, CGFloat offset, CGFloat blur, CGFloat alpha) {
    [NSGraphicsContext saveGraphicsState];
    NSShadow *s = [NSShadow new];
    s.shadowColor = [NSColor colorWithWhite:0 alpha:alpha];
    s.shadowOffset = NSMakeSize(0, -offset);
    s.shadowBlurRadius = blur;
    [s set];
    [rgb(0x152346) setFill];
    [path fill];
    [NSGraphicsContext restoreGraphicsState];
}

static void drawIcon(CGFloat scale) {
    NSBezierPath *tile = rounded(NSMakeRect(100, 100, 824, 824), 187);
    drawShadow(tile, 13 * scale, 24 * scale, 0.35);
    gradient(tile, 0x50578f, 0x101329, -70);
    gradient(rounded(NSMakeRect(104, 105, 816, 814), 184), 0x273563, 0x0b0c23, -67);

    NSBezierPath *crown = rounded(NSMakeRect(434, 749, 156, 55), 27.5);
    NSBezierPath *button = rounded(NSMakeRect(684, 682, 93, 46), 23);
    NSAffineTransform *rotation = [NSAffineTransform transform];
    [rotation translateXBy:730 yBy:705];
    [rotation rotateByDegrees:-43];
    [rotation translateXBy:-730 yBy:-705];
    [button transformUsingAffineTransform:rotation];
    drawShadow(crown, 9*scale, 14*scale, 0.4);
    gradient(crown, 0xfeffff, 0x98ebff, -80);
    gradient(button, 0x91fcff, 0x3ad8fa, -54);

    NSBezierPath *ring = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(251, 193, 522, 522)];
    [ring appendBezierPathWithOvalInRect:NSMakeRect(317, 259, 390, 390)];
    ring.windingRule = NSWindingRuleEvenOdd;
    drawShadow(ring, 14*scale, 20*scale, 0.5);
    NSGradient *glass = [[NSGradient alloc] initWithColors:@[rgb(0x91fff2), rgb(0x27dcfe),
                                                              rgb(0x4882ff), rgb(0xb185ff)]];
    [glass drawInBezierPath:ring angle:-58];
    [[NSColor colorWithWhite:1 alpha:0.28] setStroke];
    ring.lineWidth = 3;
    [ring stroke];

    NSBezierPath *play = [NSBezierPath bezierPath];
    [play moveToPoint:NSMakePoint(440, 361)];
    [play curveToPoint:NSMakePoint(485, 335) controlPoint1:NSMakePoint(440, 333) controlPoint2:NSMakePoint(460, 321)];
    [play lineToPoint:NSMakePoint(642, 427)];
    [play curveToPoint:NSMakePoint(642, 481) controlPoint1:NSMakePoint(665, 440) controlPoint2:NSMakePoint(665, 468)];
    [play lineToPoint:NSMakePoint(485, 573)];
    [play curveToPoint:NSMakePoint(440, 547) controlPoint1:NSMakePoint(460, 587) controlPoint2:NSMakePoint(440, 575)];
    [play closePath];
    drawShadow(play, 8*scale, 15*scale, 0.45);
    gradient(play, 0xffffff, 0xc9eaff, -60);
}

int main(int argc, const char *argv[]) {
    if (argc != 2) return 1;
    for (int size = 16; size <= 512; size *= 2) {
        if (size == 64) continue;
        for (int density = 1; density <= 2; density++) @autoreleasepool {
            int pixels = size * density;
            NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                pixelsWide:pixels pixelsHigh:pixels bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES
                isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            [NSGraphicsContext saveGraphicsState];
            NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
            CGFloat scale = pixels / 1024.0;
            CGContextScaleCTM(NSGraphicsContext.currentContext.CGContext, scale, scale);
            drawIcon(scale);
            [NSGraphicsContext restoreGraphicsState];
            NSString *path = [NSString stringWithFormat:@"%s/icon_%dx%d%@.png", argv[1],
                              size, size, density == 1 ? @"" : @"@2x"];
            if (![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
                  writeToFile:path atomically:YES]) return 1;
        }
    }
    return 0;
}
