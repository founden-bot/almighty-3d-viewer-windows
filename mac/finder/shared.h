#pragma once
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include "../../thumbnails/read.h"

constexpr unsigned long long LARGEST = 768ull << 20;

// A picture's points as the system's own image.
inline CGImageRef imageOf(const Pixels& p) CF_RETURNS_RETAINED;
inline CGImageRef imageOf(const Pixels& p) {
  CFDataRef bytes = CFDataCreate(nil, p.rgba.data(), (CFIndex)p.rgba.size()); CGDataProviderRef from = CGDataProviderCreateWithCFData(bytes); CFRelease(bytes);
  CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  CGImageRef image = CGImageCreate((size_t)p.width, (size_t)p.height, 8, 32, (size_t)p.width * 4, space, (CGBitmapInfo)kCGImageAlphaLast, from, nil, true, kCGRenderingIntentDefault);
  CGColorSpaceRelease(space); CGDataProviderRelease(from); return image;
}
inline NSData* bytesOf(NSURL* url) {
  NSNumber* size = nil; [url getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
  return size.unsignedLongLongValue > LARGEST ? nil : [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:nil];
}
inline NSError* unread() { return [NSError errorWithDomain:NSCocoaErrorDomain code:NSFileReadCorruptFileError userInfo:nil]; }
