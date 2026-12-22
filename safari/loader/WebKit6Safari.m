// the small part Substrate loads into Safari: decides whether the engine is used and then loads it. Safari itself stays as it is
#import <UIKit/UIKit.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define SETTINGS @"/private/var/mobile/Library/Preferences/com.aronsz26.webkit6.safari.plist"
#define GUARD @"/private/var/mobile/Library/Preferences/com.aronsz26.webkit6.safari.guard.plist"
#define LOG "/private/var/lib/webkit6/data/log.txt"
#define ENGINE "/private/var/lib/webkit6/WebKit6Safari.dylib"

static void WriteGuard(int starts) {
    [[NSDictionary dictionaryWithObject:[NSNumber numberWithInt:starts] forKey:@"starts"] writeToFile:GUARD atomically:YES];
}

@interface WK6Guard : NSObject
@end
@implementation WK6Guard
+ (void)fine { WriteGuard(0); }
+ (void)tellOff {
    BOOL german = [[[NSLocale preferredLanguages] objectAtIndex:0] hasPrefix:@"de"];
    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"WebKit6"
        message:german ? @"Safari ist mehrmals gleich nach dem Start abgestürzt. WebKit6 ist deshalb aus. Einstellungen → WebKit6 schaltet es wieder ein."
                       : @"Safari crashed several times right after its start, so WebKit6 is off. Settings → WebKit6 turns it on again."
        delegate:nil cancelButtonTitle:@"OK" otherButtonTitles:nil];
    [alert show];
    [alert release];
}
@end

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
    id enabled = [[NSDictionary dictionaryWithContentsOfFile:SETTINGS] objectForKey:@"Enabled"];
    int starts = [[[NSDictionary dictionaryWithContentsOfFile:GUARD] objectForKey:@"starts"] intValue];
    // a switch moved after the last start is a new try
    if (starts && Changed(SETTINGS) > Changed(GUARD))
        starts = 0;
    if (enabled && ![enabled boolValue])
        ;
    else if (starts >= 3) {
        [center addObserver:[WK6Guard class] selector:@selector(tellOff) name:UIApplicationDidFinishLaunchingNotification object:nil];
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
            *(void **)&start = dlsym(engine, "webkit6_safari_start");
        else
            NSLog(@"webkit6: %s", dlerror());
        if (start)
            start();
        [center addObserver:[WK6Guard class] selector:@selector(fine) name:UIApplicationDidEnterBackgroundNotification object:nil];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [WK6Guard fine]; });
    }
    [pool drain];
}
