// PNG, JPEG and WebP through the system's own reader.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#include <algorithm>
#include "../../thumbnails/picture.h"

bool decodeImage(const uint8_t* data, size_t size, Pixels& out) {
  @autoreleasepool {
    NSData* bytes = [NSData dataWithBytesNoCopy:(void*)data length:size freeWhenDone:NO];
    CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)bytes, nil); if (!source) return false;
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, nil); CFRelease(source); if (!image) return false;
    size_t w = CGImageGetWidth(image), h = CGImageGetHeight(image); if (!w || !h || w > 8192 || h > 8192) { CGImageRelease(image); return false; }
    out.width = (int)w; out.height = (int)h; out.rgba.assign(w * h * 4, 0);
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB); CGContextRef on = CGBitmapContextCreate(out.rgba.data(), w, h, 8, w * 4, space, (uint32_t)kCGImageAlphaPremultipliedLast); CGColorSpaceRelease(space);
    if (!on) { CGImageRelease(image); out = Pixels{}; return false; }
    CGContextDrawImage(on, CGRectMake(0, 0, w, h), image); CGContextRelease(on); CGImageRelease(image);
    for (size_t i = 0; i < out.rgba.size(); i += 4) { int a = out.rgba[i + 3]; if (a && a < 255) for (int k = 0; k < 3; k++) out.rgba[i + k] = (uint8_t)std::min(255, out.rgba[i + k] * 255 / a); }
    return true;
  }
}
