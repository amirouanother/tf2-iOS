#import <UIKit/UIKit.h>
#import <OpenGLES/EAGL.h>

@interface ViewController : UIViewController
@property (nonatomic, strong) EAGLContext *context;
- (void)startEngine;
- (void)shutdownEngine;
@end
