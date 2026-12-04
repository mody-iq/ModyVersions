#import "AppDelegate.h"
#import "SearchViewController.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    [UIView appearance].semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
    [[UIBarButtonItem appearanceWhenContainedInInstancesOfClasses:@[[UISearchBar class]]] setTitle:@"إلغاء"];

    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;

    SearchViewController *root = [[SearchViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:root];
    nav.view.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
    nav.navigationBar.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
    nav.navigationBar.prefersLargeTitles = YES;

    self.window.rootViewController = nav;
    [self.window makeKeyAndVisible];
    return YES;
}

@end
