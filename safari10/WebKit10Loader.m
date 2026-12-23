// the small part Substrate loads into Safari: decides whether the engine is used and then loads it. Safari itself stays as it is
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define SETTINGS @"/private/var/mobile/Library/Preferences/com.aronsz26.webkit10.safari.plist"
#define GUARD @"/private/var/mobile/Library/Preferences/com.aronsz26.webkit10.safari.guard.plist"
#define LOG "/private/var/lib/webkit10/data/log.txt"
#define ENGINE "/private/var/lib/webkit10/WebKit10Safari.dylib"

static void WriteGuard(int starts) {
    [[NSDictionary dictionaryWithObject:[NSNumber numberWithInt:starts] forKey:@"starts"] writeToFile:GUARD atomically:YES];
}

@interface UIApplication (WK10)
- (void)suspend;
@end

@interface WK10Guard : NSObject
@end
@implementation WK10Guard
+ (void)fine { WriteGuard(0); }
+ (void)tellOff {
    BOOL german = [[[NSLocale preferredLanguages] objectAtIndex:0] hasPrefix:@"de"];
    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"WebKit10"
        message:german ? @"Safari ist mehrmals gleich nach dem Start abgestürzt. WebKit10 ist deshalb aus. Im Teilen-Menü von Safari schaltest du es wieder ein."
                       : @"Safari crashed several times right after its start, so WebKit10 is off. The share menu of Safari turns it on again."
        delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil];
    [alert show];
    [alert release];
}
@end

static BOOL German(void) { return [[[NSLocale preferredLanguages] objectAtIndex:0] hasPrefix:@"de"]; }

// this system has no pane for tweaks in the settings, so the switch sits in the share panel of Safari
static BOOL Running;

@interface WK10Switch : UIActivity <UIAlertViewDelegate>
@end
@implementation WK10Switch
+ (UIActivityCategory)activityCategory { return UIActivityCategoryAction; }
- (NSString *)activityType { return @"com.aronsz26.webkit10.switch"; }
- (NSString *)activityTitle { return German() ? (Running ? @"WebKit10 ausschalten" : @"WebKit10 einschalten") : (Running ? @"Turn WebKit10 Off" : @"Turn WebKit10 On"); }
- (UIImage *)activityImage {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(60, 60), NO, 0);
    [[UIColor blackColor] set];
    NSDictionary *look = [NSDictionary dictionaryWithObject:[UIFont boldSystemFontOfSize:23] forKey:NSFontAttributeName];
    CGSize size = [@"W10" sizeWithAttributes:look];
    [@"W10" drawAtPoint:CGPointMake((60 - size.width) / 2, (60 - size.height) / 2) withAttributes:look];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}
- (BOOL)canPerformWithActivityItems:(NSArray *)items {
    (void)items;
    return YES;
}
- (void)performActivity {
    [self activityDidFinish:YES];
    [[NSOperationQueue mainQueue] addOperationWithBlock:^{ [WK10Switch ask]; }];
}
+ (void)ask {
    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"WebKit10"
        message:German() ? @"Safari schließt sich dafür. Deine Tabs bleiben." : @"Safari closes for this. Your tabs stay."
        delegate:[WK10Switch class] cancelButtonTitle:German() ? @"Abbrechen" : @"Cancel" otherButtonTitles:German() ? (Running ? @"Ausschalten" : @"Einschalten") : (Running ? @"Turn Off" : @"Turn On"), nil];
    [alert show];
    [alert release];
}
+ (void)alertView:(UIAlertView *)alert clickedButtonAtIndex:(NSInteger)index {
    if (index == alert.cancelButtonIndex)
        return;
    NSMutableDictionary *values = [NSMutableDictionary dictionaryWithContentsOfFile:SETTINGS];
    if (!values)
        values = [NSMutableDictionary dictionary];
    [values setObject:[NSNumber numberWithBool:!Running] forKey:@"Enabled"];
    if (![values writeToFile:SETTINGS atomically:YES])
        return;
    WriteGuard(0);
    // to the home screen first, so Safari keeps its tabs, then gone
    UIApplication *application = [UIApplication sharedApplication];
    [application performSelector:@selector(suspend)];
    __block UIBackgroundTaskIdentifier task = [application beginBackgroundTaskWithExpirationHandler:^{ exit(0); }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        (void)task;
        exit(0);
    });
}
@end

static id (*OldPanel)(id, SEL, NSArray *, NSArray *);
static id NewPanel(id self, SEL _cmd, NSArray *items, NSArray *activities) {
    if ([NSStringFromClass([self class]) isEqualToString:@"ActionPanel"])
        activities = [(activities ? activities : [NSArray array]) arrayByAddingObject:[[[WK10Switch alloc] init] autorelease]];
    return OldPanel(self, _cmd, items, activities);
}

static time_t Changed(NSString *path) {
    struct stat info;
    return stat([path fileSystemRepresentation], &info) ? 0 : info.st_mtime;
}

__attribute__((constructor)) static void Start(void) {
    // the service for the bookmarks carries the same identifier and shows no pages
    if (strcmp(getprogname(), "MobileSafari"))
        return;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    Method panel = class_getInstanceMethod([UIActivityViewController class], @selector(initWithActivityItems:applicationActivities:));
    if (panel)
        OldPanel = (__typeof__(OldPanel))method_setImplementation(panel, (IMP)NewPanel);
    id enabled = [[NSDictionary dictionaryWithContentsOfFile:SETTINGS] objectForKey:@"Enabled"];
    int starts = [[[NSDictionary dictionaryWithContentsOfFile:GUARD] objectForKey:@"starts"] intValue];
    // a switch moved after the last start is a new try
    if (starts && Changed(SETTINGS) > Changed(GUARD))
        starts = 0;
    if (enabled && ![enabled boolValue])
        ;
    else if (starts >= 3) {
        [center addObserver:[WK10Guard class] selector:@selector(tellOff) name:UIApplicationDidFinishLaunchingNotification object:nil];
    } else {
        // counted before anything can go wrong, forgotten when Safari ran for a while or was left
        WriteGuard(starts + 1);
        // an existing file asks for the messages of the engine, for looking into a fault
        int log = open(LOG, O_WRONLY | O_TRUNC);
        if (log >= 0) {
            dup2(log, 2);
            close(log);
        }
        void *engine = dlopen(ENGINE, RTLD_NOW | RTLD_LOCAL);
        void (*start)(void) = NULL;
        if (engine)
            *(void **)&start = dlsym(engine, "webkit10_safari_start");
        else
            NSLog(@"webkit10: %s", dlerror());
        if (start) {
            start();
            Running = YES;
        }
        [center addObserver:[WK10Guard class] selector:@selector(fine) name:UIApplicationDidEnterBackgroundNotification object:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [WK10Guard fine]; });
    }
    [pool drain];
}
