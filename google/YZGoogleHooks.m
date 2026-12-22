#import "YZGoogle.h"
#import <objc/runtime.h>
#import <objc/message.h>
#undef NSHomeDirectory

NSString *YZGoogleData(void) {
    static NSString *path;
    if (!path)
        path = [[NSHomeDirectory() stringByAppendingPathComponent:@"Library/WebKit6"] retain];
    return path;
}

static IMP YZHook(NSString *owner, NSString *message, IMP replacement) {
    Class type = NSClassFromString(owner);
    Method method = type ? class_getInstanceMethod(type, NSSelectorFromString(message)) : NULL;
    if (!method) {
        NSLog(@"webkit6: no %@ %@", owner, message);
        return NULL;
    }
    IMP old = method_getImplementation(method);
    // an inherited method gets its own entry, the class above stays as it is
    if (!class_addMethod(type, method_getName(method), replacement, method_getTypeEncoding(method)))
        method_setImplementation(method, replacement);
    return old;
}

static YZGooglePage *YZActive(UIWebView *web) {
    YZGooglePage *page = [YZGooglePage pageOfWebView:web];
    return page.active ? page : nil;
}

static void (*old_loadRequest)(id, SEL, NSURLRequest *);
static void new_loadRequest(UIWebView *self, SEL _cmd, NSURLRequest *request) {
    NSString *method = [request HTTPMethod];
    if ([YZGooglePage handlesURL:[request URL]] && (!method || [method isEqualToString:@"GET"])) {
        YZGooglePage *page = [YZGooglePage takeOver:self];
        if (page) {
            [page loadRequest:request];
            return;
        }
    }
    [YZActive(self) leave];
    old_loadRequest(self, _cmd, request);
}

static void (*old_loadHTML)(id, SEL, NSString *, NSURL *);
static void new_loadHTML(UIWebView *self, SEL _cmd, NSString *html, NSURL *base) {
    YZGooglePage *page = [html length] && [YZGooglePage handlesURL:base] ? [YZGooglePage takeOver:self] : nil;
    if (page) {
        [page loadHTML:html address:base];
        return;
    }
    [YZActive(self) leave];
    old_loadHTML(self, _cmd, html, base);
}

static void (*old_loadData)(id, SEL, NSData *, NSString *, NSString *, NSURL *);
static void new_loadData(UIWebView *self, SEL _cmd, NSData *data, NSString *type, NSString *encoding, NSURL *base) {
    NSString *html = nil;
    if ([type hasPrefix:@"text/html"] && [YZGooglePage handlesURL:base]) {
        CFStringEncoding known = [encoding length] ? CFStringConvertIANACharSetNameToEncoding((CFStringRef)encoding) : kCFStringEncodingUTF8;
        html = [[[NSString alloc] initWithData:data encoding:known == kCFStringEncodingInvalidId ? NSUTF8StringEncoding : CFStringConvertEncodingToNSStringEncoding(known)] autorelease];
    }
    YZGooglePage *page = [html length] ? [YZGooglePage takeOver:self] : nil;
    if (page) {
        [page loadHTML:html address:base];
        return;
    }
    [YZActive(self) leave];
    old_loadData(self, _cmd, data, type, encoding, base);
}

static void (*old_reload)(id, SEL);
static void new_reload(UIWebView *self, SEL _cmd) {
    YZGooglePage *page = YZActive(self);
    page ? [page reload] : old_reload(self, _cmd);
}
static void (*old_stop)(id, SEL);
static void new_stop(UIWebView *self, SEL _cmd) {
    [YZActive(self) stop];
    old_stop(self, _cmd);
}
static void (*old_goBack)(id, SEL);
static void new_goBack(UIWebView *self, SEL _cmd) {
    YZGooglePage *page = YZActive(self);
    page ? [page go:-1] : old_goBack(self, _cmd);
}
static void (*old_goForward)(id, SEL);
static void new_goForward(UIWebView *self, SEL _cmd) {
    YZGooglePage *page = YZActive(self);
    page ? [page go:1] : old_goForward(self, _cmd);
}
static BOOL (*old_canGoBack)(id, SEL);
static BOOL new_canGoBack(UIWebView *self, SEL _cmd) {
    YZGooglePage *page = YZActive(self);
    return page ? [page canGo:-1] : old_canGoBack(self, _cmd);
}
static BOOL (*old_canGoForward)(id, SEL);
static BOOL new_canGoForward(UIWebView *self, SEL _cmd) {
    YZGooglePage *page = YZActive(self);
    return page ? [page canGo:1] : old_canGoForward(self, _cmd);
}
static BOOL (*old_isLoading)(id, SEL);
static BOOL new_isLoading(UIWebView *self, SEL _cmd) {
    YZGooglePage *page = YZActive(self);
    return page ? page.loading : old_isLoading(self, _cmd);
}
static NSURLRequest *(*old_request)(id, SEL);
static NSURLRequest *new_request(UIWebView *self, SEL _cmd) {
    YZGooglePage *page = YZActive(self);
    return page ? [page request] : old_request(self, _cmd);
}
static NSString *(*old_evaluate)(id, SEL, NSString *);
static NSString *new_evaluate(UIWebView *self, SEL _cmd, NSString *script) {
    YZGooglePage *page = YZActive(self);
    return page ? [page evaluate:script] : old_evaluate(self, _cmd, script);
}
static void (*old_dealloc)(id, SEL);
static void new_dealloc(UIWebView *self, SEL _cmd) {
    [YZGooglePage webViewGoes:self];
    old_dealloc(self, _cmd);
}
// under a finger the empty view of the system puts its own height here, the page then bounces back to its top
static void (*old_contentSize)(id, SEL, CGSize);
static void new_contentSize(UIScrollView *self, SEL _cmd, CGSize size) {
    UIView *web = self.superview;
    YZGooglePage *page = [web isKindOfClass:[UIWebView class]] ? YZActive((UIWebView *)web) : nil;
    if (!page || page.sizing)
        old_contentSize(self, _cmd, size);
}
// settings, privacy, browsing: clear third party cookies
static void (*old_cookiesCleared)(id, SEL);
static void new_cookiesCleared(id self, SEL _cmd) {
    [YZGooglePage clearSiteData];
    old_cookiesCleared(self, _cmd);
}

@interface YZGoogleWatcher : NSObject
@end
@implementation YZGoogleWatcher
+ (void)memory { [YZGooglePage releaseMemory]; }
+ (void)background { [YZGooglePage enterBackground]; }
+ (void)foreground { [YZGooglePage leaveBackground]; }
@end

#define YZTake(name, message) old_##name = (__typeof__(old_##name))YZHook(@"UIWebView", @message, (IMP)new_##name)

__attribute__((visibility("default"))) void webkit6_google_start(void) {
    yozora_initialize_javascript();
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    YZTake(loadRequest, "loadRequest:");
    YZTake(loadHTML, "loadHTMLString:baseURL:");
    YZTake(loadData, "loadData:MIMEType:textEncodingName:baseURL:");
    YZTake(reload, "reload");
    YZTake(stop, "stopLoading");
    YZTake(goBack, "goBack");
    YZTake(goForward, "goForward");
    YZTake(canGoBack, "canGoBack");
    YZTake(canGoForward, "canGoForward");
    YZTake(isLoading, "isLoading");
    YZTake(request, "request");
    YZTake(evaluate, "stringByEvaluatingJavaScriptFromString:");
    YZTake(dealloc, "dealloc");
    old_contentSize = (__typeof__(old_contentSize))YZHook(@"_UIWebViewScrollView", @"setContentSize:", (IMP)new_contentSize);
    old_cookiesCleared = (__typeof__(old_cookiesCleared))YZHook(@"GMOSearchDomainManager", @"cookiesCleared", (IMP)new_cookiesCleared);
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:[YZGoogleWatcher class] selector:@selector(memory) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    [center addObserver:[YZGoogleWatcher class] selector:@selector(background) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [center addObserver:[YZGoogleWatcher class] selector:@selector(foreground) name:UIApplicationWillEnterForegroundNotification object:nil];
    [pool drain];
}
