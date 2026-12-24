// The picture of a 3D file in Finder: Quick Look asks for it, the shared code (thumbnails/) draws it.
#import <QuickLookThumbnailing/QuickLookThumbnailing.h>
#import "shared.h"

@interface ModelThumbnail : QLThumbnailProvider
@end

@implementation ModelThumbnail
- (void)provideThumbnailForFileRequest:(QLFileThumbnailRequest*)request completionHandler:(void (^)(QLThumbnailReply*, NSError*))done {
  @autoreleasepool {
    NSData* file = bytesOf(request.fileURL); CGFloat side = MIN(request.maximumSize.width, request.maximumSize.height); Pixels p; bool drawn = false;
    try { drawn = file && drawModel((const uint8_t*)file.bytes, file.length, (int)MIN(1024, MAX(32, side * request.scale)), p); } catch (const std::exception&) {}
    if (!drawn) return done(nil, unread());
    CGImageRef image = imageOf(p);
    done([QLThumbnailReply replyWithContextSize:CGSizeMake(side, side) drawingBlock:^BOOL(CGContextRef on) { CGContextSetInterpolationQuality(on, kCGInterpolationHigh); CGContextDrawImage(on, CGRectMake(0, 0, side, side), image); CGImageRelease(image); return YES; }], nil);
  }
}
@end
