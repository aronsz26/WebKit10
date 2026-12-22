// force-included like safari/YZSafariPrefix.h. the library in the google app keeps its data in the container of that app
#ifdef __OBJC__
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
@interface NSBundle (YZSafari)
+ (NSBundle *)yz_mainBundle;
@end
@interface NSUserDefaults (YZSafari)
+ (NSUserDefaults *)yz_standardUserDefaults;
@end
NSString *YZSafariHome(void);
NSString *YZGoogleData(void);
#define YZSafariData YZGoogleData()
#define YZSafariSettingsPath [YZGoogleData() stringByAppendingPathComponent:@"settings.plist"]
#define NSHomeDirectory YZSafariHome
#define mainBundle yz_mainBundle
#define standardUserDefaults yz_standardUserDefaults
#endif
// no relay here: the sandbox of an app lets it listen on its own port
