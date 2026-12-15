#import "FF7MetalView.h"

#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#include <os/lock.h>

#include "ff7_platform.h"

/* Screen glow and screen reflection.
 *
 * The game's CAMetalLayer stays opaque, so iOS can send it straight to the display without
 * compositing it every frame. Behind it sits a second, small CAMetalLayer, the backdrop: about
 * 30 times a second the finished game frame is shrunk to 1/8 of its size and blurred on the
 * GPU (two passes over a few thousand pixels), and Core Animation stretches that over the bars
 * (glow) or mirrors it below the picture (reflection). This replaces a CAReplicatorLayer that
 * made the game layer non-opaque and a full-screen UIKit material blur over it.
 *
 * The engine's renderer calls ff7_mtl_present_hook at each present (bgfx patch 0006 in the
 * core), with its command buffer and the frame's drawable texture. */

static const NSUInteger kBackdropDivisor = 8;
/* about 30 updates a second: every frame at 30 FPS, every other at 60, every 4th at 120
 * (a little under 1/30 s, so frame-time jitter does not skip one) */
static const CFTimeInterval kBackdropInterval = 0.030;
/* the backdrop's brightness (was a dark material blur; glow also had a 10% black veil) */
static const float kGlowDim = 0.62f;
static const float kReflectionDim = 0.8f;

typedef NS_ENUM(NSInteger, FF7BackdropMode) {
  FF7BackdropOff = 0,
  FF7BackdropGlow = 1,
  FF7BackdropReflection = 2,
};

static const char kBackdropShaders[] = R"(
#include <metal_stdlib>
using namespace metal;

struct V { float4 pos [[position]]; float2 uv; };

vertex V ff7_backdrop_vertex(uint vid [[vertex_id]]) {
  float2 p = float2((vid << 1) & 2, vid & 2);
  V o;
  o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0);
  o.uv = float2(p.x, 1.0 - p.y);
  return o;
}

constexpr sampler lin(filter::linear, address::clamp_to_edge);

/* each output pixel is the mean of the 8x8 source texels under it: 16 bilinear taps, each
 * between four texels */
fragment float4 ff7_backdrop_shrink(V in [[stage_in]], texture2d<float> src [[texture(0)]]) {
  float2 t = 1.0 / float2(src.get_width(), src.get_height());
  float3 c = float3(0.0);
  for (int y = -3; y <= 3; y += 2) {
    for (int x = -3; x <= 3; x += 2) {
      c += src.sample(lin, in.uv + float2(x, y) * t).rgb;
    }
  }
  return float4(c / 16.0, 1.0);
}

struct BlurParams { float flip; float dim; };

/* a soft blur at the small size; Core Animation's stretch smooths it further */
fragment float4 ff7_backdrop_blur(V in [[stage_in]], texture2d<float> src [[texture(0)]],
                                  constant BlurParams &p [[buffer(0)]]) {
  float2 uv = in.uv;
  if (p.flip > 0.5) { uv.y = 1.0 - uv.y; }
  float2 t = 1.0 / float2(src.get_width(), src.get_height());
  float3 c = src.sample(lin, uv).rgb * 0.2;
  c += (src.sample(lin, uv + float2( 1.5,  1.5) * t).rgb + src.sample(lin, uv + float2(-1.5,  1.5) * t).rgb
      + src.sample(lin, uv + float2( 1.5, -1.5) * t).rgb + src.sample(lin, uv + float2(-1.5, -1.5) * t).rgb) * 0.125;
  c += (src.sample(lin, uv + float2( 3.0,  0.0) * t).rgb + src.sample(lin, uv + float2(-3.0,  0.0) * t).rgb
      + src.sample(lin, uv + float2( 0.0,  3.0) * t).rgb + src.sample(lin, uv + float2( 0.0, -3.0) * t).rgb) * 0.075;
  return float4(c * p.dim, 1.0);
}
)";

/* The backdrop's GPU side, shared by the main thread (mode, layer) and the thread that
 * presents the game's frames (the engine's render thread, or the display link before it). */
@interface FF7Backdrop : NSObject
+ (instancetype)shared;
- (void)setLayer:(CAMetalLayer *)layer mode:(FF7BackdropMode)mode owner:(id)owner;
- (void)encodeInto:(id<MTLCommandBuffer>)buffer from:(id<MTLTexture>)frame;
@end

@implementation FF7Backdrop {
  os_unfair_lock _lock;
  /* held while encoding: the display link draws before the engine takes over presenting,
   * the engine's render thread after, and the two may overlap for a frame */
  os_unfair_lock _encode;
  id<MTLDevice> _device;
  /* [0] for BGRA8Unorm, [1] for BGRA8Unorm_sRGB (bgfx's sRGB back buffer): the small copy
   * and the backdrop take the game frame's format, so colours are not converted twice */
  /* one per game layer format: BGRA8, BGRA8 sRGB, RGBA16F (HDR highlights) */
  id<MTLRenderPipelineState> _shrink[3];
  id<MTLRenderPipelineState> _blur[3];
  id<MTLTexture> _small;
  __weak id _owner;
  CAMetalLayer *_layer;
  FF7BackdropMode _mode;
  CFTimeInterval _last;
  BOOL _due;
}

+ (instancetype)shared {
  static FF7Backdrop *shared;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    shared = [FF7Backdrop new];
  });
  return shared;
}

- (instancetype)init {
  self = [super init];
  if (!self) {
    return nil;
  }
  _lock = OS_UNFAIR_LOCK_INIT;
  _encode = OS_UNFAIR_LOCK_INIT;
  _device = MTLCreateSystemDefaultDevice();
  /* the two small pipelines are compiled once, off the main thread; until they are ready
   * the backdrop stays black */
  id<MTLDevice> device = _device;
  __weak FF7Backdrop *weakSelf = self;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
    NSError *error = nil;
    id<MTLLibrary> lib = [device newLibraryWithSource:[NSString stringWithUTF8String:kBackdropShaders] options:nil error:&error];
    if (!lib) {
      NSLog(@"FF7MetalView: backdrop shaders: %@", error);
      return;
    }
    id<MTLRenderPipelineState> states[6] = {nil, nil, nil, nil, nil, nil};
    NSString *names[2] = {@"ff7_backdrop_shrink", @"ff7_backdrop_blur"};
    MTLPixelFormat formats[3] = {MTLPixelFormatBGRA8Unorm, MTLPixelFormatBGRA8Unorm_sRGB,
                                 MTLPixelFormatRGBA16Float};
    for (int i = 0; i < 6; ++i) {
      MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
      d.vertexFunction = [lib newFunctionWithName:@"ff7_backdrop_vertex"];
      d.fragmentFunction = [lib newFunctionWithName:names[i / 3]];
      d.colorAttachments[0].pixelFormat = formats[i % 3];
      states[i] = [device newRenderPipelineStateWithDescriptor:d error:&error];
      if (!states[i]) {
        NSLog(@"FF7MetalView: backdrop pipeline %@: %@", names[i / 3], error);
        return;
      }
    }
    FF7Backdrop *strongSelf = weakSelf;
    if (!strongSelf) {
      return;
    }
    os_unfair_lock_lock(&strongSelf->_lock);
    for (int i = 0; i < 3; ++i) {
      strongSelf->_shrink[i] = states[i];
      strongSelf->_blur[i] = states[3 + i];
    }
    strongSelf->_due = YES;
    os_unfair_lock_unlock(&strongSelf->_lock);
  });
  return self;
}

- (void)setLayer:(CAMetalLayer *)layer mode:(FF7BackdropMode)mode owner:(id)owner {
  os_unfair_lock_lock(&_lock);
  /* a view going away only clears the backdrop if it is still the one shown */
  if (layer || _owner == owner || _owner == nil) {
    if (_mode != mode || _layer != layer) {
      _due = YES;   // draw at the next frame, not up to 1/30 s later
    }
    _layer = layer;
    _mode = layer ? mode : FF7BackdropOff;
    _owner = layer ? owner : nil;
  }
  os_unfair_lock_unlock(&_lock);
}

- (void)encodeInto:(id<MTLCommandBuffer>)buffer from:(id<MTLTexture>)frame {
  os_unfair_lock_lock(&_lock);
  FF7BackdropMode mode = _mode;
  CAMetalLayer *layer = _layer;
  MTLPixelFormat format = frame.pixelFormat;
  int f = format == MTLPixelFormatBGRA8Unorm_sRGB ? 1 : format == MTLPixelFormatRGBA16Float ? 2 : 0;
  id<MTLRenderPipelineState> shrink = _shrink[f], blur = _blur[f];
  BOOL known = format == MTLPixelFormatBGRA8Unorm || format == MTLPixelFormatBGRA8Unorm_sRGB
               || format == MTLPixelFormatRGBA16Float;
  CFTimeInterval now = CACurrentMediaTime();
  BOOL go = known && mode != FF7BackdropOff && layer && shrink && blur && frame && buffer
            && (_due || now - _last >= kBackdropInterval);
  if (go) {
    _last = now;
    _due = NO;
  }
  os_unfair_lock_unlock(&_lock);
  /* the game layer is shader-readable only while the backdrop is on (framebufferOnly NO) */
  if (!go || frame.framebufferOnly) {
    return;
  }
  os_unfair_lock_lock(&_encode);
  [self encodeInto:buffer from:frame mode:mode layer:layer shrink:shrink blur:blur];
  os_unfair_lock_unlock(&_encode);
}

- (void)encodeInto:(id<MTLCommandBuffer>)buffer
              from:(id<MTLTexture>)frame
              mode:(FF7BackdropMode)mode
             layer:(CAMetalLayer *)layer
            shrink:(id<MTLRenderPipelineState>)shrink
              blur:(id<MTLRenderPipelineState>)blur {
  MTLPixelFormat format = frame.pixelFormat;
  NSUInteger w = MAX(frame.width / kBackdropDivisor, 1);
  NSUInteger h = MAX(frame.height / kBackdropDivisor, 1);
  if (!_small || _small.width != w || _small.height != h || _small.pixelFormat != format) {
    MTLTextureDescriptor *d =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
                                                           width:w
                                                          height:h
                                                       mipmapped:NO];
    d.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
    d.storageMode = MTLStorageModePrivate;
    _small = [_device newTextureWithDescriptor:d];
    if (!_small) {
      return;
    }
  }
  /* the engine set the game layer's format after the last layout (an sRGB back buffer):
   * the backdrop takes it on the main thread, and is drawn from the next update */
  if (layer.pixelFormat != format) {
    dispatch_async(dispatch_get_main_queue(), ^{
      layer.pixelFormat = format;
    });
    return;
  }
  /* the backdrop's few drawables come back well within 1/30 s, so this does not hold up
   * the game's present */
  id<CAMetalDrawable> out = [layer nextDrawable];
  if (!out || out.texture.pixelFormat != format) {
    return;
  }

  MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
  pass.colorAttachments[0].texture = _small;
  pass.colorAttachments[0].loadAction = MTLLoadActionDontCare;
  pass.colorAttachments[0].storeAction = MTLStoreActionStore;
  id<MTLRenderCommandEncoder> e = [buffer renderCommandEncoderWithDescriptor:pass];
  e.label = @"FF7 backdrop shrink";
  [e setRenderPipelineState:shrink];
  [e setFragmentTexture:frame atIndex:0];
  [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
  [e endEncoding];

  pass.colorAttachments[0].texture = out.texture;
  e = [buffer renderCommandEncoderWithDescriptor:pass];
  e.label = @"FF7 backdrop blur";
  struct {
    float flip;
    float dim;
  } params = {mode == FF7BackdropReflection ? 1.f : 0.f,
              mode == FF7BackdropReflection ? kReflectionDim : kGlowDim};
  [e setRenderPipelineState:blur];
  [e setFragmentTexture:_small atIndex:0];
  [e setFragmentBytes:&params length:sizeof(params) atIndex:0];
  [e drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
  [e endEncoding];
  [buffer presentDrawable:out];
}

@end

/* bgfx's Metal renderer calls this at each present (core patch 0006; a weak null pointer in
 * the engine, this definition wins). The launcher-only target has no engine and no caller. */
static void ff7_backdrop_present(void *commandBuffer, void *texture) {
  @autoreleasepool {
    [[FF7Backdrop shared] encodeInto:(__bridge id<MTLCommandBuffer>)commandBuffer
                                from:(__bridge id<MTLTexture>)texture];
  }
}
extern "C" {
void (*ff7_mtl_present_hook)(void *commandBuffer, void *texture) = ff7_backdrop_present;
}

/* The display link's rate (Hz), for the core's catch-up frame skipping (boosters.cpp reads it
 * each frame through this weak hook): 120 on a ProMotion screen, 60 in Low Power Mode. Set on
 * the main thread by -tick:, read on the game thread; 0 until the first tick. */
static volatile float g_display_hz;
extern "C" float ff7_platform_display_hz(void) { return g_display_hz; }

/* HDR highlights: how far past SDR white the screen can show now (UIScreen.currentEDRHeadroom,
 * 1 when it can't), read each frame by the core's post shaders (FFNx-edr patch). Capped: at low
 * brightness the headroom can reach 8 or more, and a spell at 8x white in a dark room glares. */
static const float kEDRMaxHeadroom = 3.0f;
static volatile float g_edr_headroom = 1.0f;
extern "C" float ff7_platform_edr_headroom(void) { return g_edr_headroom; }

@implementation FF7MetalView {
  id<MTLDevice> _device;
  id<MTLCommandQueue> _queue;
  CADisplayLink *_link;
  /* the screen _link follows: the device's, or a TV's (TV mode moves this view there) */
  __weak UIScreen *_linkScreen;
  CAMetalLayer *_metal;
  /* the small blurred copy, behind the game layer: enlarged over the bars (glow) or mirrored
   * below the picture (reflection) */
  CAMetalLayer *_backdrop;
  /* the engine made the game layer half-float (HDR highlights): extended sRGB */
  BOOL _edr;
}

- (void)setReflection:(BOOL)reflection {
  if (_reflection == reflection) {
    return;
  }
  _reflection = reflection;
  [self updateBackdrop];
}

- (void)setGlowScale:(CGFloat)glowScale {
  if (_glowScale == glowScale) {
    return;
  }
  _glowScale = glowScale;
  [self updateBackdrop];
}

- (FF7BackdropMode)backdropMode {
  if (_reflection) {
    return FF7BackdropReflection;
  }
  return _glowScale > 1.001 ? FF7BackdropGlow : FF7BackdropOff;
}

- (void)updateBackdrop {
  FF7BackdropMode mode = self.window ? [self backdropMode] : FF7BackdropOff;
  CGRect b = self.layer.bounds;
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  /* sampling the game's frame needs a shader-readable drawable; off, the layer keeps the
   * cheaper framebuffer-only kind */
  _metal.framebufferOnly = (mode == FF7BackdropOff);
  /* the engine may switch the game layer to sRGB; the backdrop follows */
  if (_backdrop.pixelFormat != _metal.pixelFormat) {
    _backdrop.pixelFormat = _metal.pixelFormat;
  }
  _backdrop.hidden = (mode == FF7BackdropOff);
  _backdrop.bounds = b;
  if (mode == FF7BackdropGlow) {
    /* the picture's size, enlarged about its centre to fill the bars */
    _backdrop.position = CGPointMake(CGRectGetMidX(b), CGRectGetMidY(b));
    _backdrop.transform = CATransform3DMakeScale(_glowScale, _glowScale, 1);
  } else {
    /* just below the picture, the same size (the shader draws it upside down) */
    _backdrop.position = CGPointMake(CGRectGetMidX(b), CGRectGetMaxY(b) + CGRectGetHeight(b) / 2);
    _backdrop.transform = CATransform3DIdentity;
  }
  [CATransaction commit];
  [[FF7Backdrop shared] setLayer:(mode == FF7BackdropOff ? nil : _backdrop) mode:mode owner:self];
}

- (instancetype)initWithFrame:(CGRect)frame {
  self = [super initWithFrame:frame];
  if (!self) {
    return nil;
  }
  _device = MTLCreateSystemDefaultDevice();

  _backdrop = [CAMetalLayer layer];
  _backdrop.device = _device;
  _backdrop.pixelFormat = MTLPixelFormatBGRA8Unorm;
  _backdrop.framebufferOnly = YES;
  _backdrop.opaque = YES;
  _backdrop.backgroundColor = UIColor.blackColor.CGColor;
  _backdrop.hidden = YES;
  /* the stretch is the last bit of blur: smooth, not blocky */
  _backdrop.magnificationFilter = kCAFilterLinear;
  _backdrop.allowsNextDrawableTimeout = YES;
  [self.layer addSublayer:_backdrop];

  _metal = [CAMetalLayer layer];
  [self.layer addSublayer:_metal];
  CAMetalLayer *layer = _metal;
  layer.device = _device;
  layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
  layer.framebufferOnly = YES;
  /* always opaque: the game's layer can then go straight to the display */
  layer.opaque = YES;
  _queue = [_device newCommandQueue];
  self.backgroundColor = [UIColor blackColor];
  self.multipleTouchEnabled = YES;
  _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
  /* up to the screen's own rate (120 Hz on ProMotion screens, Info.plist
   * CADisableMinimumFrameDurationOnPhone); FFNx's limiter sets the game's rate */
  _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 120);
  [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
  return self;
}

- (void)dealloc {
  [_link invalidate];
  [[FF7Backdrop shared] setLayer:nil mode:FF7BackdropOff owner:self];
  ff7_platform_set_window(NULL, 0, 0);
}

- (void)didMoveToWindow {
  [super didMoveToWindow];
  /* on a TV the frames follow its refresh (60 Hz, as a rule), not the device's */
  UIScreen *screen = self.window.windowScene.screen;
  if (screen && screen != _linkScreen) {
    [_link invalidate];
    _link = [screen displayLinkWithTarget:self selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 120);
    [_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    _linkScreen = screen;
  }
  _link.paused = (self.window == nil);
  [self updateBackdrop];
}

- (void)layoutSubviews {
  [super layoutSubviews];
  CAMetalLayer *layer = _metal;
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  layer.frame = self.layer.bounds;
  [CATransaction commit];
  CGFloat scale = self.traitCollection.displayScale;
  if (scale <= 0) {
    scale = self.window.screen.scale;
  }
  layer.contentsScale = scale;
  CGSize drawable = CGSizeMake(self.bounds.size.width * scale,
                               self.bounds.size.height * scale);
  [self updateBackdrop];
  if (drawable.width < 1 || drawable.height < 1) {
    return;
  }
  /* the backdrop's pixels are the shrunk frame's, stretched by Core Animation */
  _backdrop.contentsScale = scale / kBackdropDivisor;
  _backdrop.drawableSize = CGSizeMake(MAX(floor(drawable.width / kBackdropDivisor), 1),
                                      MAX(floor(drawable.height / kBackdropDivisor), 1));
  layer.drawableSize = drawable;
  ff7_platform_set_window((__bridge void *)layer, (int)drawable.width,
                          (int)drawable.height);
}

/* HDR highlights: the engine sets the game layer half-float when enable_edr is on (it reads
 * FFNx.toml at start); the layers then take extended sRGB, so values past 1.0 show brighter
 * than white. The post shaders keep sRGB's curve (not linear light), so the picture below the
 * highlights is the same with or without. Back to the default colour space if it goes back. */
- (void)followEngineColour {
  BOOL edr = _metal.pixelFormat == MTLPixelFormatRGBA16Float;
  if (edr == _edr) {
    return;
  }
  _edr = edr;
  CGColorSpaceRef space = edr ? CGColorSpaceCreateWithName(kCGColorSpaceExtendedSRGB) : NULL;
  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  for (CAMetalLayer *layer in @[ _metal, _backdrop ]) {
    layer.colorspace = space;
    layer.wantsExtendedDynamicRangeContent = edr;
  }
  [CATransaction commit];
  CGColorSpaceRelease(space);
  fprintf(stderr, "[metal] game layer %s: %s\n", edr ? "half-float" : "back to 8-bit",
          edr ? "extended sRGB, EDR on" : "default colour space");
  [self updateBackdrop];
}

- (void)tick:(CADisplayLink *)link {
  const CFTimeInterval period = link.targetTimestamp - link.timestamp;
  if (period > 0.002) {
    g_display_hz = (float)round(1.0 / period);
  }
  [self followEngineColour];
  if (_edr) {
    UIScreen *screen = self.window.windowScene.screen;
    const float headroom = screen ? (float)screen.currentEDRHeadroom : 1.0f;
    g_edr_headroom = headroom > 1.0f ? MIN(headroom, kEDRMaxHeadroom) : 1.0f;
  }
  if (ff7_engine_owns_present()) {
    ff7_platform_note_present();
    return;
  }
  CAMetalLayer *layer = _metal;
  id<CAMetalDrawable> drawable = [layer nextDrawable];
  if (!drawable || !_queue) {
    return;
  }
  float r = 0, g = 0, b = 0, a = 1;
  ff7_platform_clear_color(&r, &g, &b, &a);
  MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
  pass.colorAttachments[0].texture = drawable.texture;
  pass.colorAttachments[0].loadAction = MTLLoadActionClear;
  pass.colorAttachments[0].storeAction = MTLStoreActionStore;
  pass.colorAttachments[0].clearColor = MTLClearColorMake(r, g, b, a);
  id<MTLCommandBuffer> buffer = [_queue commandBuffer];
  id<MTLRenderCommandEncoder> encoder =
      [buffer renderCommandEncoderWithDescriptor:pass];
  [encoder endEncoding];
  /* before the engine draws, the backdrop follows the status colour */
  [[FF7Backdrop shared] encodeInto:buffer from:drawable.texture];
  [buffer presentDrawable:drawable];
  [buffer commit];
  ff7_platform_note_present();
}

@end
