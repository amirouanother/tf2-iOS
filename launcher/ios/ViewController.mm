#import "ViewController.h"
#include <pthread.h>
#include <string.h>
#include <stdio.h>

#include "tier0/dbg.h"
#include "tier0/icommandline.h"
#include "appframework/ilaunchermgr.h"
#include "inputsystem/InputEnums.h"

// UIKit ILauncherMgr: set view/context before engine starts
#include "appframework/uikitmgr.h"

// Touch bridge: posts IE_Finger* events directly to CInputSystem
extern "C" void iOS_TouchEvent( int eventType, int fingerId, float x, float y, float dx, float dy );

extern "C" int LauncherMain(int argc, char **argv);

static pthread_t s_engineThread;
static char *s_engineArgv[64];
static int s_engineArgc = 0;
static bool s_engineRunning = false;
static bool s_engineShouldQuit = false;

static void SetDefaultArgs()
{
    s_engineArgc = 0;
    s_engineArgv[s_engineArgc++] = strdup("hl2_ios");
    s_engineArgv[s_engineArgc++] = strdup("-game");
    s_engineArgv[s_engineArgc++] = strdup("tf");
    s_engineArgv[s_engineArgc++] = strdup("-fullscreen");
    s_engineArgv[s_engineArgc++] = strdup("-nosteam");
    s_engineArgv[s_engineArgc++] = strdup("-insecure");
    s_engineArgv[s_engineArgc] = NULL;
}

static void *EngineThreadEntry(void *arg)
{
    ViewController *vc = (__bridge ViewController *)arg;

    Msg("iOS: Engine thread started\n");

    SetDefaultArgs();
    int ret = LauncherMain(s_engineArgc, s_engineArgv);

    Msg("iOS: Engine thread exited with code %d\n", ret);

    s_engineRunning = false;
    return NULL;
}

@implementation ViewController

+ (Class)layerClass
{
    return [CAEAGLLayer class];
}

- (void)loadView
{
    CGRect frame = [[UIScreen mainScreen] bounds];
    self.view = [[UIView alloc] initWithFrame:frame];

    CAEAGLLayer *eaglLayer = (CAEAGLLayer *)self.view.layer;
    eaglLayer.opaque = YES;
    eaglLayer.drawableProperties = @{
        kEAGLDrawablePropertyRetainedBacking: @NO,
        kEAGLDrawablePropertyColorFormat: kEAGLColorFormatRGBA8
    };
}

- (void)viewDidLoad
{
    [super viewDidLoad];

    self.context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES3];
    if (!self.context)
    {
        self.context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    }

    if (!self.context)
    {
        Msg("iOS: Failed to create EAGLContext\n");
        return;
    }

    Msg("iOS: EAGLContext created successfully\n");

    // Set the view and context on the UIKitMgr BEFORE starting the engine
    // The mgr will be created when launcher.cpp calls CreateSDLMgr()
    UIKitMgr_SetViewAndContext( self.view, self.context );

    // Set environment variables the engine expects (mirrors Android launcher)
    NSString *resPath = [[NSBundle mainBundle] resourcePath];
    NSString *fwPath = [[NSBundle mainBundle] privateFrameworksPath];
    setenv("VALVE_GAME_PATH", [resPath UTF8String], 1);
    setenv("APP_LIB_PATH", [fwPath UTF8String], 1);
    setenv("APP_DATA_PATH", [resPath UTF8String], 1);
    setenv("APP_MOD_LIB", "", 1);

    [[NSNotificationCenter defaultCenter] addObserver:self
        selector:@selector(applicationWillResignActive:)
        name:UIApplicationWillResignActiveNotification
        object:nil];

    [[NSNotificationCenter defaultCenter] addObserver:self
        selector:@selector(applicationDidBecomeActive:)
        name:UIApplicationDidBecomeActiveNotification
        object:nil];

    [self startEngine];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self shutdownEngine];
}

- (void)startEngine
{
    if (s_engineRunning)
        return;

    s_engineRunning = true;
    s_engineShouldQuit = false;

    pthread_create(&s_engineThread, NULL, EngineThreadEntry, (__bridge void *)self);
    pthread_detach(s_engineThread);
}

- (void)shutdownEngine
{
    s_engineShouldQuit = true;
}

#pragma mark - Touch Handling

// Post touch events to the engine's input system via the touch_uikit bridge.
// Coordinates are normalized [0..1] as the engine expects from SDL touch events.
- (void)postTouchEvent:(int)type touch:(UITouch *)touch
{
    CGPoint loc = [touch locationInView:self.view];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;

    float nx = (w > 0) ? (float)(loc.x / w) : 0.0f;
    float ny = (h > 0) ? (float)(loc.y / h) : 0.0f;

    CGPoint prev = [touch previousLocationInView:self.view];
    float ddx = (float)((loc.x - prev.x) / (w > 0 ? w : 1.0f));
    float ddy = (float)((loc.y - prev.y) / (h > 0 ? h : 1.0f));

    iOS_TouchEvent( type, (int)(unsigned long)touch, nx, ny, ddx, ddy );
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event
{
    for (UITouch *touch in touches)
    {
        [self postTouchEvent:IE_FingerDown touch:touch];
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event
{
    for (UITouch *touch in touches)
    {
        [self postTouchEvent:IE_FingerMotion touch:touch];
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event
{
    for (UITouch *touch in touches)
    {
        [self postTouchEvent:IE_FingerUp touch:touch];
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event
{
    [self touchesEnded:touches withEvent:event];
}

#pragma mark - App Lifecycle Notifications

- (void)applicationWillResignActive:(NSNotification *)notification
{
    Msg("iOS: App will resign active\n");
}

- (void)applicationDidBecomeActive:(NSNotification *)notification
{
    Msg("iOS: App did become active\n");
}

- (BOOL)prefersStatusBarHidden
{
    return YES;
}

- (BOOL)shouldAutorotate
{
    return YES;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations
{
    return UIInterfaceOrientationMaskLandscape;
}

@end
