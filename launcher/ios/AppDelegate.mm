#import "AppDelegate.h"
#import "ViewController.h"
#include "tier0/dbg.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions
{
    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    self.window.rootViewController = [[ViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)applicationWillResignActive:(UIApplication *)application
{
    Msg("iOS: applicationWillResignActive\n");
}

- (void)applicationDidEnterBackground:(UIApplication *)application
{
    Msg("iOS: applicationDidEnterBackground\n");
}

- (void)applicationWillEnterForeground:(UIApplication *)application
{
    Msg("iOS: applicationWillEnterForeground\n");
}

- (void)applicationDidBecomeActive:(UIApplication *)application
{
    Msg("iOS: applicationDidBecomeActive\n");
}

- (void)applicationWillTerminate:(UIApplication *)application
{
    Msg("iOS: applicationWillTerminate\n");
}

@end
