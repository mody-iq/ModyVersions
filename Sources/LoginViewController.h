#import <UIKit/UIKit.h>

@interface LoginViewController : UIViewController
@property (nonatomic, copy) void (^onLogin)(void);
@end
