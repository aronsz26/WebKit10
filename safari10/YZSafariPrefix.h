// force-included into every file of the library that goes into Safari: the files of the app ask for their bundle and their settings,
// which are not Safari's
#ifdef __OBJC__
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
@interface NSBundle (YZSafari)
+ (NSBundle *)yz_mainBundle;
@end
// the settings of the browser in a file of their own, with the calls of NSUserDefaults that the app uses
@interface NSUserDefaults (YZSafari)
+ (NSUserDefaults *)yz_standardUserDefaults;
@end
NSString *YZSafariHome(void);
#define NSHomeDirectory YZSafariHome
#define mainBundle yz_mainBundle
#define standardUserDefaults yz_standardUserDefaults
#endif
