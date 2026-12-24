// The space bar on a 3D file in Finder, and a tap on one in Files on an iPhone or iPad: the model itself, to turn with the mouse
// or a finger. A file that only carries a picture (G-code, Blender) shows that picture.
#include <TargetConditionals.h>
#if TARGET_OS_IPHONE
#import <QuickLook/QuickLook.h>
#import <UIKit/UIKit.h>
#define NSColor UIColor
#define NSImage UIImage
#define NSView UIView
#define NSViewController UIViewController
#else
#import <Cocoa/Cocoa.h>
#import <Quartz/Quartz.h>
#endif
#import <SceneKit/SceneKit.h>
#import "shared.h"

@interface ModelPreview : NSViewController <QLPreviewingController>
@end

static NSColor* colourOf(const Material& m) {
  CGFloat c[4] = {m.r, m.g, m.b, 1}; CGColorSpaceRef linear = CGColorSpaceCreateWithName(kCGColorSpaceLinearSRGB); CGColorRef made = CGColorCreate(linear, c); CGColorSpaceRelease(linear);
  NSColor* colour = [NSColor colorWithCGColor:made]; CGColorRelease(made); return colour;
}

static SCNNode* nodeOf(const Model& m) {
  SCNNode* all = [SCNNode node]; std::vector<std::vector<uint32_t>> by(m.materials.size());
  for (size_t i = 0; i < m.triangles.size(); i++) { size_t k = (size_t)m.triangles[i].material; by[k < by.size() ? k : 0].push_back((uint32_t)i); }
  NSMutableDictionary<NSNumber*, id>* pictures = [NSMutableDictionary dictionary];
  for (size_t k = 0; k < by.size(); k++) {
    if (by[k].empty()) continue;
    size_t n = by[k].size() * 3; NSMutableData *points = [NSMutableData dataWithLength:n * 12], *ways = [NSMutableData dataWithLength:n * 12], *maps = [NSMutableData dataWithLength:n * 8], *colours = [NSMutableData dataWithLength:n * 16], *order = [NSMutableData dataWithLength:n * 4];
    float *p = (float*)points.mutableBytes, *w = (float*)ways.mutableBytes, *u = (float*)maps.mutableBytes, *c = (float*)colours.mutableBytes; uint32_t* o = (uint32_t*)order.mutableBytes; bool coloured = false; size_t at = 0;
    for (uint32_t i : by[k]) for (const Corner& q : m.triangles[i].c) {
      p[at * 3] = q.p.x; p[at * 3 + 1] = q.p.y; p[at * 3 + 2] = q.p.z; w[at * 3] = q.n.x; w[at * 3 + 1] = q.n.y; w[at * 3 + 2] = q.n.z; u[at * 2] = q.u; u[at * 2 + 1] = q.v;
      for (int j = 0; j < 4; j++) c[at * 4 + j] = (q.colour >> (8 * j) & 255) / 255.f;
      coloured = coloured || q.colour != 0xffffffff; o[at] = (uint32_t)at; at++;
    }
    auto source = [&](NSData* d, SCNGeometrySourceSemantic s, NSInteger parts) { return [SCNGeometrySource geometrySourceWithData:d semantic:s vectorCount:(NSInteger)n floatComponents:YES componentsPerVector:parts bytesPerComponent:4 dataOffset:0 dataStride:parts * 4]; };
    NSMutableArray* sources = [@[source(points, SCNGeometrySourceSemanticVertex, 3), source(ways, SCNGeometrySourceSemanticNormal, 3), source(maps, SCNGeometrySourceSemanticTexcoord, 2)] mutableCopy];
    if (coloured) [sources addObject:source(colours, SCNGeometrySourceSemanticColor, 4)];
    SCNGeometry* shape = [SCNGeometry geometryWithSources:sources elements:@[[SCNGeometryElement geometryElementWithData:order primitiveType:SCNGeometryPrimitiveTypeTriangles primitiveCount:(NSInteger)by[k].size() bytesPerIndex:4]]];
    const Material& from = m.materials[k]; SCNMaterial* look = [SCNMaterial material]; look.lightingModelName = SCNLightingModelPhysicallyBased; look.roughness.contents = @0.62; look.metalness.contents = @0.0; look.doubleSided = from.twoSided; look.diffuse.contents = colourOf(from);
    if (from.texture >= 0 && (size_t)from.texture < m.textures.size() && m.textures[(size_t)from.texture].width > 0) {
      NSNumber* id_ = @(from.texture); if (!pictures[id_]) pictures[id_] = CFBridgingRelease(imageOf(m.textures[(size_t)from.texture]));
      look.diffuse.contents = pictures[id_]; look.diffuse.wrapS = look.diffuse.wrapT = SCNWrapModeRepeat; look.diffuse.mipFilter = SCNFilterModeLinear; look.multiply.contents = colourOf(from);
      if (from.cutout) look.shaderModifiers = @{SCNShaderModifierEntryPointFragment: @"if (_surface.diffuse.a < 0.5) discard_fragment();"};
    }
    if (from.blend) { look.transparency = from.a; look.blendMode = SCNBlendModeAlpha; look.writesToDepthBuffer = NO; shape.firstMaterial = look; }
    shape.firstMaterial = look; SCNNode* node = [SCNNode nodeWithGeometry:shape]; node.renderingOrder = from.blend ? 1 : 0; [all addChildNode:node];
  }
  if (m.zUp) all.simdEulerAngles = simd_make_float3((float)-M_PI_2, 0, 0);
  return all;
}

// A plain bright room, so the shapes read from every side.
static NSImage* room() {
#if TARGET_OS_IPHONE
  UIGraphicsImageRendererFormat* plain = [UIGraphicsImageRendererFormat preferredFormat]; plain.scale = 1;
  return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(256, 128) format:plain] imageWithActions:^(UIGraphicsImageRendererContext* on) {
    CGColorSpaceRef grey = CGColorSpaceCreateDeviceGray(); CGFloat shades[] = {1, 1, 0.86, 1, 0.62, 1, 0.42, 1}, places[] = {0, 0.44, 0.52, 1}; CGGradientRef from = CGGradientCreateWithColorComponents(grey, shades, places, 4);
    CGContextDrawLinearGradient(on.CGContext, from, CGPointZero, CGPointMake(0, 128), 0); CGGradientRelease(from); CGColorSpaceRelease(grey); }];
#else
  return [NSImage imageWithSize:NSMakeSize(256, 128) flipped:NO drawingHandler:^BOOL(NSRect r) {
    [[[NSGradient alloc] initWithColorsAndLocations:[NSColor colorWithWhite:0.42 alpha:1], 0.0, [NSColor colorWithWhite:0.62 alpha:1], 0.48, [NSColor colorWithWhite:0.86 alpha:1], 0.56, [NSColor colorWithWhite:1 alpha:1], 1.0, nil] drawInRect:r angle:90]; return YES; }];
#endif
}

@implementation ModelPreview {
  NSView* stage;
#if TARGET_OS_IPHONE
  UILabel* words;
#else
  NSTextField* words;
#endif
}
- (void)loadView {
#if TARGET_OS_IPHONE
  self.view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 390, 640)]; self.view.backgroundColor = UIColor.systemBackgroundColor;
  words = [UILabel new]; words.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; words.textColor = UIColor.secondaryLabelColor; words.translatesAutoresizingMaskIntoConstraints = NO;
#else
  self.view = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 900, 640)];
  words = [NSTextField labelWithString:@""]; words.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize]; words.textColor = NSColor.secondaryLabelColor; words.translatesAutoresizingMaskIntoConstraints = NO;
#endif
}
- (void)show:(NSView*)view saying:(NSString*)text {
  stage = view; view.frame = self.view.bounds; 
#if TARGET_OS_IPHONE
  view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; words.text = text;
#else
  view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable; words.stringValue = text;
#endif
  [self.view addSubview:view]; [self.view addSubview:words];
  [NSLayoutConstraint activateConstraints:@[[words.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:14], [words.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-12]]];
}
- (void)preparePreviewOfFileAtURL:(NSURL*)url completionHandler:(void (^)(NSError*))done {
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    NSData* file = bytesOf(url); auto model = std::make_shared<Model>(); model->shapes = true; bool read = false;
    try { read = file && readModel((const uint8_t*)file.bytes, file.length, *model); } catch (const std::exception&) {}
    SCNNode* node = read && model->own.width <= 0 ? nodeOf(*model) : nil; NSImage* own = nil;
    if (read && !node) { CGImageRef i = imageOf(model->own); 
#if TARGET_OS_IPHONE
      own = [UIImage imageWithCGImage:i];
#else
      own = [[NSImage alloc] initWithCGImage:i size:NSMakeSize(model->own.width, model->own.height)];
#endif
      CGImageRelease(i); }
    size_t count = model->triangles.size();
    dispatch_async(dispatch_get_main_queue(), ^{
      if (!read) return done(unread());
      if (own) {
#if TARGET_OS_IPHONE
        UIImageView* v = [[UIImageView alloc] initWithImage:own]; v.contentMode = UIViewContentModeScaleAspectFit;
#else
        NSImageView* v = [NSImageView imageViewWithImage:own]; v.imageScaling = NSImageScaleProportionallyUpOrDown;
#endif
        [self show:v saying:@""]; return done(nil); }
      SCNScene* scene = [SCNScene scene]; [scene.rootNode addChildNode:node]; scene.lightingEnvironment.contents = (id)room(); scene.lightingEnvironment.intensity = 1.1;
      SCNVector3 lo, hi; [scene.rootNode getBoundingBoxMin:&lo max:&hi]; simd_float3 a = SCNVector3ToFloat3(lo), b = SCNVector3ToFloat3(hi), middle = (a + b) / 2, span = b - a; float around = MAX(simd_length(span) / 2, 1e-6f);
      // The same side as the picture in Finder: from the front, a little from the right and above; a flat piece from higher up.
      float flat = span.y / MAX(MAX(span.x, span.z), 1e-9f), down = 0.32f + 0.62f * MIN(1.f, MAX(0.f, (0.35f - flat) / 0.25f)), aside = 0.52f; simd_float3 back = {sinf(aside) * cosf(down), sinf(down), cosf(aside) * cosf(down)};
      SCNNode* eye = [SCNNode node]; eye.camera = [SCNCamera camera]; eye.camera.fieldOfView = 32; float far = around / sinf(16 * (float)M_PI / 180) * 1.02f; eye.camera.zNear = far / 200; eye.camera.zFar = far * 20; eye.simdPosition = middle + back * far; [eye lookAt:SCNVector3FromFloat3(middle)];
      SCNNode* key = [SCNNode node]; key.light = [SCNLight light]; key.light.type = SCNLightTypeDirectional; key.light.intensity = 620; key.simdEulerAngles = simd_make_float3(-0.75f, -0.5f, 0); [eye addChildNode:key]; [scene.rootNode addChildNode:eye];
      SCNView* v = [[SCNView alloc] initWithFrame:self.view.bounds options:nil]; v.scene = scene; v.pointOfView = eye; v.antialiasingMode = SCNAntialiasingModeMultisampling4X; 
#if TARGET_OS_IPHONE
      v.backgroundColor = UIColor.systemBackgroundColor;
      // A phone held upright is narrow: the model fits its width there, and its height when it lies.
      eye.camera.projectionDirection = self.view.bounds.size.width < self.view.bounds.size.height ? SCNCameraProjectionDirectionHorizontal : SCNCameraProjectionDirectionVertical;
#else
      v.backgroundColor = NSColor.textBackgroundColor;
#endif
       v.allowsCameraControl = YES;
      v.defaultCameraController.interactionMode = SCNInteractionModeOrbitTurntable; v.defaultCameraController.target = SCNVector3FromFloat3(middle); v.defaultCameraController.maximumVerticalAngle = 89; v.defaultCameraController.minimumVerticalAngle = -89;
      NSNumberFormatter* f = [NSNumberFormatter new]; f.numberStyle = NSNumberFormatterDecimalStyle;
      [self show:v saying:[NSString stringWithFormat:@"%@ triangles", [f stringFromNumber:@(count)]]]; done(nil);
    });
  });
}
@end
