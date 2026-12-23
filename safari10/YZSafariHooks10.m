// where Safari of ios 10 meets the new engine. its web view stays, and every question to it is answered by the page over it. a web view
// without a page of ours answers as before, so files, readers and other schemes keep the engine of the system
#import "YZSafari10.h"
#import "../app/YZSettings.h"
#import <objc/runtime.h>
#include <sys/resource.h>
#include "yozora_core.h"
int yozora_gl_set_allowed(int allowed);
#import "../app/YZSheets.h"
#include <notify.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <mach/mach.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/ucontext.h>
#include <unistd.h>

static IMP YZHook(NSString *name, NSString *selector, IMP replacement) {
    Class type = NSClassFromString(name);
    SEL sel = NSSelectorFromString(selector);
    Method method = type ? class_getInstanceMethod(type, sel) : NULL;
    if (!method) {
        NSLog(@"webkit10: %@ has no %@", name, selector);
        return NULL;
    }
    IMP before = method_getImplementation(method);
    if (!class_addMethod(type, sel, replacement, method_getTypeEncoding(method)))
        method_setImplementation(method, replacement);
    return before;
}

#define PAGE [YZSafariPage pageOfView:self]

#pragma mark loading

static id (*old_loadRequest)(id, SEL, NSURLRequest *);
static id new_loadRequest(id self, SEL _cmd, NSURLRequest *request) {
    NSURL *url = [request URL];
    YZSafariPage *page = PAGE;
    if (page && [[[url scheme] lowercaseString] isEqualToString:@"javascript"]) {
        [page runScript:[[[url absoluteString] substringFromIndex:11] stringByRemovingPercentEncoding] completion:nil];
        return nil;
    }
    if (!page && YZSafariReaderKeeps(url))
        return nil;
    NSString *method = [request HTTPMethod];
    if (YZSafariHandlesURL(url) && ![[request HTTPBody] length] && (!method || [method isEqualToString:@"GET"])) {
        [[YZSafariPage takeOverView:self] loadURL:url];
        return nil;
    }
    [YZSafariPage leaveView:self];
    return old_loadRequest(self, _cmd, request);
}
static id (*old_loadHTML)(id, SEL, NSString *, NSURL *);
static id new_loadHTML(id self, SEL _cmd, NSString *text, NSURL *base) {
    [YZSafariPage leaveView:self];
    return old_loadHTML(self, _cmd, text, base);
}
static void (*old_loadAlternate)(id, SEL, NSString *, NSURL *, NSURL *);
static void new_loadAlternate(id self, SEL _cmd, NSString *text, NSURL *base, NSURL *failed) {
    [YZSafariPage leaveView:self];
    old_loadAlternate(self, _cmd, text, base, failed);
}
static id (*old_loadFile)(id, SEL, NSURL *, NSURL *);
static id new_loadFile(id self, SEL _cmd, NSURL *url, NSURL *access) {
    [YZSafariPage leaveView:self];
    return old_loadFile(self, _cmd, url, access);
}
static id (*old_goBack)(id, SEL);
static id new_goBack(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    if (!page)
        return old_goBack(self, _cmd);
    [page go:-1];
    return nil;
}
static id (*old_goForward)(id, SEL);
static id new_goForward(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    if (!page)
        return old_goForward(self, _cmd);
    [page go:1];
    return nil;
}
static id (*old_goToItem)(id, SEL, id);
static id new_goToItem(id self, SEL _cmd, id item) {
    YZSafariPage *page = PAGE;
    if (!page || ![item isKindOfClass:[YZSafariItem class]])
        return old_goToItem(self, _cmd, item);
    [page goToItem:item];
    return nil;
}
static void (*old_desktop)(id, SEL);
static void new_desktop(id self, SEL _cmd) {
    YZSafariPage *page = [YZSafariPage pageOfView:YZIvar(self, "_webView")];
    if (!page)
        old_desktop(self, _cmd);
    else
        [page requestDesktopSite];
}
static BOOL (*old_isDesktop)(id, SEL);
static BOOL new_isDesktop(id self, SEL _cmd) {
    YZSafariPage *page = [YZSafariPage pageOfView:YZIvar(self, "_webView")];
    return page ? [page desktop] : old_isDesktop(self, _cmd);
}
static id (*old_reload)(id, SEL);
static id new_reload(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    if (!page)
        return old_reload(self, _cmd);
    [page reload];
    return nil;
}
static id (*old_reloadOrigin)(id, SEL);
static id new_reloadOrigin(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    if (!page)
        return old_reloadOrigin(self, _cmd);
    [page reload];
    return nil;
}
static id (*old_reloadPlain)(id, SEL);
static id new_reloadPlain(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    if (!page)
        return old_reloadPlain(self, _cmd);
    [page reload];
    return nil;
}
static void (*old_stop)(id, SEL);
static void new_stop(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    if (page)
        [page stop];
    else
        old_stop(self, _cmd);
}
static void (*old_close)(id, SEL);
static void new_close(id self, SEL _cmd) {
    [YZSafariPage leaveView:self];
    old_close(self, _cmd);
}
static void (*old_script)(id, SEL, NSString *, void (^)(id, NSError *));
static void new_script(id self, SEL _cmd, NSString *source, void (^completion)(id, NSError *)) {
    YZSafariPage *page = PAGE;
    if (page)
        [page runScript:source completion:completion];
    else
        old_script(self, _cmd, source, completion);
}

#pragma mark what Safari asks

static NSURL *(*old_url)(id, SEL);
static NSURL *new_url(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    return page ? page.URL : old_url(self, _cmd);
}
static NSURL *(*old_committed)(id, SEL);
static NSURL *new_committed(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    return page ? page.committedURL : old_committed(self, _cmd);
}
static NSString *(*old_title)(id, SEL);
static NSString *new_title(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    return page ? page.title : old_title(self, _cmd);
}
static double (*old_progress)(id, SEL);
static double new_progress(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    return page ? page.progress : old_progress(self, _cmd);
}
static BOOL (*old_loading)(id, SEL);
static BOOL new_loading(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    return page ? page.loading : old_loading(self, _cmd);
}
static BOOL (*old_requests)(id, SEL);
static BOOL new_requests(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    return page ? page.loading : old_requests(self, _cmd);
}
static BOOL (*old_canBack)(id, SEL);
static BOOL new_canBack(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    return page ? [page canGo:-1] : old_canBack(self, _cmd);
}
static BOOL (*old_canForward)(id, SEL);
static BOOL new_canForward(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    return page ? [page canGo:1] : old_canForward(self, _cmd);
}
static BOOL (*old_secure)(id, SEL);
static BOOL new_secure(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    return page ? page.secure : old_secure(self, _cmd);
}
static id (*old_list)(id, SEL);
static id new_list(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    return page ? [page list] : old_list(self, _cmd);
}
static BOOL (*old_image)(id, SEL);
static BOOL new_image(id self, SEL _cmd) { return PAGE ? NO : old_image(self, _cmd); }
static BOOL (*old_pdf)(id, SEL);
static BOOL new_pdf(id self, SEL _cmd) { return PAGE ? NO : old_pdf(self, _cmd); }
static NSURL *(*old_unreachable)(id, SEL);
static NSURL *new_unreachable(id self, SEL _cmd) { return PAGE ? nil : old_unreachable(self, _cmd); }
static void *(*old_trust)(id, SEL);
static void *new_trust(id self, SEL _cmd) { return PAGE ? NULL : old_trust(self, _cmd); }
static NSString *(*old_organization)(id, SEL);
static NSString *new_organization(id self, SEL _cmd) { return PAGE ? nil : old_organization(self, _cmd); }

#pragma mark what is kept of a tab

static id (*old_state)(id, SEL);
static id new_state(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    if (!page)
        return old_state(self, _cmd);
    NSData *data = [page stateData];
    return data ? [[[NSClassFromString(@"_WKSessionState") alloc] initWithData:data] autorelease] : nil;
}
static id (*old_restore)(id, SEL, id, BOOL);
static id new_restore(id self, SEL _cmd, id state, BOOL navigate) {
    NSInteger current;
    NSArray *items = [state respondsToSelector:@selector(data)] ? YZSafariStateItems([state data], &current) : nil;
    if (items && current >= 0 && YZSafariHandlesURL([[items objectAtIndex:current] URL]) && [[YZSafariPage takeOverView:self] restoreStateData:[state data] navigate:navigate])
        return nil;
    [YZSafariPage leaveView:self];
    return old_restore(self, _cmd, state, navigate);
}

#pragma mark picture and place

static void (*old_picture)(id, SEL, CGRect, CGFloat, void (^)(CGImageRef));
static void new_picture(id self, SEL _cmd, CGRect rect, CGFloat width, void (^completion)(CGImageRef)) {
    YZSafariPage *page = PAGE;
    if (page)
        completion([[page pictureOfRect:rect width:width] CGImage]);
    else
        old_picture(self, _cmd, rect, width, completion);
}
static void (*old_insets)(id, SEL, UIEdgeInsets);
static void new_insets(id self, SEL _cmd, UIEdgeInsets insets) {
    old_insets(self, _cmd, insets);
    [PAGE setInsets:insets];
}
static void (*old_geometry)(id, SEL);
static void new_geometry(id self, SEL _cmd) {
    old_geometry(self, _cmd);
    // Safari reads from its own scroll view how far the bars may go, which rests at the top of an empty page
    if ([self isShowingFavorites] || ![YZSafariPage shownPageOfBrowser:self])
        return;
    id animator = YZIvar(self, "_dynamicBarAnimator");
    [animator setMinimumTopBarHeight:0];
    [animator setMaximumBottomBarOffset:CGFLOAT_MAX];
}
static BOOL (*old_canHide)(id, SEL, id, CGFloat);
static BOOL new_canHide(id self, SEL _cmd, id animator, CGFloat offset) {
    return [YZSafariPage shownPageOfBrowser:self] ? YES : old_canHide(self, _cmd, animator, offset);
}
static BOOL (*old_scrollToTop)(id, SEL, id);
static BOOL new_scrollToTop(id self, SEL _cmd, id scroll) {
    YZSafariPage *page = [YZSafariPage shownPageOfBrowser:self];
    if (!page || scroll != YZIvar(self, "_scrollView"))
        return old_scrollToTop(self, _cmd, scroll);
    [page scrollToTop];
    return NO;
}
static BOOL (*old_canScrollToTop)(id, SEL, id);
static BOOL new_canScrollToTop(id self, SEL _cmd, id scroll) {
    return [YZSafariPage shownPageOfBrowser:self] && scroll == YZIvar(self, "_scrollView") ? YES : old_canScrollToTop(self, _cmd, scroll);
}
static void (*old_private)(id, SEL, BOOL);
static void new_private(id self, SEL _cmd, BOOL enabled) {
    old_private(self, _cmd, enabled);
    [YZSafariPage settingsChanged];
}

#pragma mark find on page

static void (*old_count)(id, SEL, NSString *, NSUInteger, NSUInteger);
static void new_count(id self, SEL _cmd, NSString *text, NSUInteger options, NSUInteger most) {
    YZSafariPage *page = PAGE;
    if (page)
        [page countMatches:text];
    else
        old_count(self, _cmd, text, options, most);
}
static void (*old_find)(id, SEL, NSString *, NSUInteger, NSUInteger);
static void new_find(id self, SEL _cmd, NSString *text, NSUInteger options, NSUInteger most) {
    YZSafariPage *page = PAGE;
    // _WKFindOptionsBackwards
    if (page)
        [page find:text backwards:(options & (1 << 3)) != 0];
    else
        old_find(self, _cmd, text, options, most);
}
static void (*old_hideFind)(id, SEL);
static void new_hideFind(id self, SEL _cmd) {
    YZSafariPage *page = PAGE;
    if (page)
        [page endFind];
    else
        old_hideFind(self, _cmd);
}

#pragma mark start

@interface YZSafariWatcher : NSObject
@end
@implementation YZSafariWatcher
+ (void)memory { [YZSafariPage releaseMemory]; }
+ (void)background {
    [YZSafariPage enterBackground];
    // last: the system ends an app that still draws with the graphics chip in the background
    yozora_gl_set_allowed(0);
}
+ (void)foreground {
    yozora_gl_set_allowed(1);
    [YZSafariPage leaveBackground];
}
@end

#define YZTake(name, owner, message) old_##name = (__typeof__(old_##name))YZHook(@owner, @message, (IMP)new_##name)

// tests only: the code around a crash inside of generated code, no crash report keeps it. then the crash goes its usual way
static int YZTestFile = -1;
static void YZTestCrash(int signal_number, siginfo_t *info, void *context) {
    (void)info;
    _STRUCT_ARM_THREAD_STATE64 *state = &((ucontext_t *)context)->uc_mcontext->__ss;
    unsigned long long places[] = { state->__pc, state->__lr, state->__x[4], state->__x[9], state->__x[8], state->__sp, state->__x[26], state->__x[16] };
    for (unsigned i = 0; i < sizeof places / sizeof places[0]; i++) {
        unsigned char bytes[512];
        vm_size_t got = 0;
        vm_address_t from = (places[i] & ~3ULL) - 256;
        if (vm_read_overwrite(mach_task_self(), from, sizeof bytes, (vm_address_t)bytes, &got) != KERN_SUCCESS)
            got = 0;
        dprintf(YZTestFile, "\n@%u %llx from %lx:", i, places[i], (unsigned long)from);
        for (vm_size_t k = 0; k < got; k += 4)
            dprintf(YZTestFile, " %08x", *(unsigned *)(bytes + k));
    }
    fsync(YZTestFile);
    signal(signal_number, SIG_DFL);
}

// tests only: where every thread stands, for a page that hangs
static void YZTestStacks(void) {
    int file = open("/private/var/lib/webkit10/data/stapel.txt", O_WRONLY | O_CREAT | O_TRUNC, 0644);
    thread_act_array_t threads;
    mach_msg_type_number_t count = 0;
    if (file < 0 || task_threads(mach_task_self(), &threads, &count) != KERN_SUCCESS)
        return;
    for (unsigned i = 0; i < count; i++) {
        if (threads[i] == mach_thread_self())
            continue;
        unsigned long long frames[64];
        unsigned depth = 0;
        thread_suspend(threads[i]);
        _STRUCT_ARM_THREAD_STATE64 state;
        mach_msg_type_number_t size = ARM_THREAD_STATE64_COUNT;
        if (thread_get_state(threads[i], ARM_THREAD_STATE64, (thread_state_t)&state, &size) == KERN_SUCCESS) {
            frames[depth++] = state.__pc;
            frames[depth++] = state.__lr;
            unsigned long long fp = state.__fp, pair[2];
            vm_size_t got;
            while (fp && depth < 64 && vm_read_overwrite(mach_task_self(), (vm_address_t)fp, sizeof pair, (vm_address_t)pair, &got) == KERN_SUCCESS) {
                frames[depth++] = pair[1];
                if (pair[0] <= fp)
                    break;
                fp = pair[0];
            }
        }
        thread_resume(threads[i]);
        dprintf(file, "Thread %u\n", i);
        for (unsigned k = 0; k < depth; k++) {
            Dl_info info;
            if (dladdr((void *)(uintptr_t)frames[k], &info) && info.dli_fname)
                dprintf(file, "%llx %lx %s %s\n", frames[k], (unsigned long)(frames[k] - (uintptr_t)info.dli_fbase), strrchr(info.dli_fname, '/') + 1, info.dli_sname ? info.dli_sname : "?");
            else
                dprintf(file, "%llx 0 ? ?\n", frames[k]);
        }
    }
    close(file);
}

// 400 looks at the busiest thread, 10 ms apart: one line of distances into the engine per look. ios10/profil.sh reads them
static void YZTestProfile(void) {
    thread_act_array_t threads;
    mach_msg_type_number_t count = 0;
    if (task_threads(mach_task_self(), &threads, &count) != KERN_SUCCESS)
        return;
    thread_act_t busiest = 0;
    int most = -1;
    for (unsigned i = 0; i < count; i++) {
        thread_basic_info_data_t info;
        mach_msg_type_number_t size = THREAD_BASIC_INFO_COUNT;
        if (thread_info(threads[i], THREAD_BASIC_INFO, (thread_info_t)&info, &size) == KERN_SUCCESS && info.cpu_usage > most) {
            most = info.cpu_usage;
            busiest = threads[i];
        }
    }
    int file = open("/private/var/lib/webkit10/data/profil.txt", O_WRONLY | O_CREAT | O_TRUNC, 0644);
    Dl_info own;
    dladdr((void *)YZTestProfile, &own);
    for (unsigned look = 0; look < 400 && file >= 0; look++) {
        unsigned long long frames[80];
        unsigned depth = 0;
        thread_suspend(busiest);
        _STRUCT_ARM_THREAD_STATE64 state;
        mach_msg_type_number_t size = ARM_THREAD_STATE64_COUNT;
        if (thread_get_state(busiest, ARM_THREAD_STATE64, (thread_state_t)&state, &size) == KERN_SUCCESS) {
            frames[depth++] = state.__pc;
            unsigned long long fp = state.__fp, pair[2];
            vm_size_t got;
            while (fp && depth < 80 && vm_read_overwrite(mach_task_self(), (vm_address_t)fp, sizeof pair, (vm_address_t)pair, &got) == KERN_SUCCESS) {
                frames[depth++] = pair[1];
                if (pair[0] <= fp)
                    break;
                fp = pair[0];
            }
        }
        thread_resume(busiest);
        for (unsigned k = 0; k < depth; k++)
            dprintf(file, "%llx ", frames[k] - (unsigned long long)own.dli_fbase);
        dprintf(file, "\n");
        usleep(10000);
    }
    close(file);
}

static void YZTestSetup(void) {
    if (access("/private/var/lib/webkit10/data/log.txt", W_OK))
        return;
    FILE *file = fopen("/private/var/lib/webkit10/data/umgebung.txt", "r");
    char line[256];
    while (file && fgets(line, sizeof line, file)) {
        line[strcspn(line, "\r\n")] = 0;
        char *value = strchr(line, '=');
        if (value) {
            *value = 0;
            setenv(line, value + 1, 1);
        }
    }
    if (file)
        fclose(file);
    YZTestFile = open("/private/var/lib/webkit10/data/absturz.txt", O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (YZTestFile < 0)
        return;
    static char stack[64 * 1024];
    stack_t alternate = { stack, sizeof stack, 0 };
    sigaltstack(&alternate, NULL);
    struct sigaction action;
    memset(&action, 0, sizeof action);
    action.sa_sigaction = YZTestCrash;
    action.sa_flags = SA_SIGINFO | SA_ONSTACK;
    int signals[] = { SIGSEGV, SIGBUS, SIGILL, SIGTRAP };
    for (int i = 0; i < 4; i++)
        sigaction(signals[i], &action, NULL);
}

__attribute__((visibility("default"))) void webkit10_safari_start(void) {
    YZTestSetup();
    // sockets, databases and stored files of all tabs share this number, 256 is little for a page of many servers
    struct rlimit files;
    if (!getrlimit(RLIMIT_NOFILE, &files) && files.rlim_cur < 1000) {
        rlim_t before = files.rlim_cur;
        files.rlim_cur = files.rlim_max < 1000 ? files.rlim_max : 1000;
        int failed = setrlimit(RLIMIT_NOFILE, &files);
        if (YZTestFile > 0)
            fprintf(stderr, "open files %llu, now %llu%s\n", (unsigned long long)before, (unsigned long long)files.rlim_cur, failed ? " refused" : "");
    }
    yozora_initialize_javascript();
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    CGSize glass = [[UIScreen mainScreen] bounds].size;
    YZSheetSystemLook = YES;
    yozora_set_screen_size((unsigned)MIN(glass.width, glass.height), (unsigned)MAX(glass.width, glass.height));
    YZSafariReaderStart();
    YZTake(loadRequest, "_SFWebView", "loadRequest:");
    YZTake(loadHTML, "_SFWebView", "loadHTMLString:baseURL:");
    YZTake(loadAlternate, "_SFWebView", "_loadAlternateHTMLString:baseURL:forUnreachableURL:");
    YZTake(loadFile, "_SFWebView", "loadFileURL:allowingReadAccessToURL:");
    YZTake(goBack, "_SFWebView", "goBack");
    YZTake(goForward, "_SFWebView", "goForward");
    YZTake(goToItem, "_SFWebView", "goToBackForwardListItem:");
    YZTake(reload, "_SFWebView", "reload");
    YZTake(reloadOrigin, "_SFWebView", "reloadFromOrigin");
    YZTake(reloadPlain, "_SFWebView", "_reloadWithoutContentBlockers");
    YZTake(stop, "_SFWebView", "stopLoading");
    YZTake(close, "_SFWebView", "_close");
    YZTake(script, "_SFWebView", "evaluateJavaScript:completionHandler:");
    YZTake(url, "_SFWebView", "URL");
    YZTake(desktop, "_SFReloadOptionsController", "requestDesktopSite");
    YZTake(isDesktop, "_SFReloadOptionsController", "loadedUsingDesktopUserAgent");
    YZTake(committed, "_SFWebView", "_committedURL");
    YZTake(title, "_SFWebView", "title");
    YZTake(progress, "_SFWebView", "estimatedProgress");
    YZTake(loading, "_SFWebView", "isLoading");
    YZTake(requests, "_SFWebView", "_networkRequestsInProgress");
    YZTake(canBack, "_SFWebView", "canGoBack");
    YZTake(canForward, "_SFWebView", "canGoForward");
    YZTake(secure, "_SFWebView", "hasOnlySecureContent");
    YZTake(list, "_SFWebView", "backForwardList");
    YZTake(image, "_SFWebView", "_isDisplayingStandaloneImageDocument");
    YZTake(pdf, "_SFWebView", "_isDisplayingPDF");
    YZTake(unreachable, "_SFWebView", "_unreachableURL");
    YZTake(trust, "_SFWebView", "_serverTrust");
    YZTake(organization, "_SFWebView", "evOrganizationName");
    YZTake(state, "_SFWebView", "_sessionState");
    YZTake(restore, "_SFWebView", "_restoreSessionState:andNavigate:");
    YZTake(picture, "_SFWebView", "_snapshotRect:intoImageOfWidth:completionHandler:");
    YZTake(insets, "_SFWebView", "_setObscuredInsets:");
    YZTake(count, "_SFWebView", "_countStringMatches:options:maxCount:");
    YZTake(find, "_SFWebView", "_findString:options:maxCount:");
    YZTake(hideFind, "_SFWebView", "_hideFindUI");
    YZTake(geometry, "BrowserController", "updateDynamicBarGeometry");
    YZTake(canHide, "BrowserController", "dynamicBarAnimator:canHideBarsByDraggingWithOffset:");
    YZTake(scrollToTop, "BrowserController", "scrollViewShouldScrollToTop:");
    YZTake(canScrollToTop, "BrowserController", "_canScrollToTopInView:");
    YZTake(private, "BrowserController", "setPrivateBrowsingEnabled:");
    // for tests only, and only while the log is kept: opens the address in data/test.txt in the tab in front
    if (!access("/private/var/lib/webkit10/data/log.txt", W_OK)) {
        int token, other, memory, turn, profile;
        // the glass stays on while pages are tested
        [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:nil
                                                      usingBlock:^(NSNotification *note) { [(UIApplication *)[note object] setIdleTimerDisabled:YES]; }];
        notify_register_dispatch("com.aronsz26.webkit10.stacks", &other, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^(int which) {
            (void)which;
            yozora_log_network();
            YZTestStacks();
        });
        notify_register_dispatch("com.aronsz26.webkit10.profile", &profile, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^(int which) {
            (void)which;
            YZTestProfile();
        });
        // what the system counts against the app, resident memory has the pages of the engine file in it
        // nobody turns the phone in a test: upright and lying in turn
        notify_register_dispatch("com.aronsz26.webkit10.turn", &turn, dispatch_get_main_queue(), ^(int which) {
            (void)which;
            BOOL lying = UIInterfaceOrientationIsLandscape([UIApplication sharedApplication].statusBarOrientation);
            [[UIDevice currentDevice] setValue:[NSNumber numberWithInteger:lying ? UIDeviceOrientationPortrait : UIDeviceOrientationLandscapeLeft] forKey:@"orientation"];
        });
#ifdef YZ_PROFILE_COUNTS
        // the build that counts what pages run writes its numbers when it is asked to
        static int counts;
        notify_register_dispatch("com.aronsz26.webkit10.counts", &counts, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^(int which) {
            (void)which;
            extern void __llvm_profile_set_filename(const char *);
            extern int __llvm_profile_write_file(void);
            __llvm_profile_set_filename("/private/var/lib/webkit10/data/zaehler.profraw");
            int failed = __llvm_profile_write_file();
            fprintf(stderr, "COUNTS written %d\n", failed);
        });
#endif
        notify_register_dispatch("com.aronsz26.webkit10.memory", &memory, dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^(int which) {
            (void)which;
            yozora_log_memory();
            task_vm_info_data_t info;
            mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
            if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) == KERN_SUCCESS)
                fprintf(stderr, "MEMORY %llu MB, resident %llu\n", info.phys_footprint >> 20, (unsigned long long)info.resident_size >> 20);
        });
        notify_register_dispatch("com.aronsz26.webkit10.test", &token, dispatch_get_main_queue(), ^(int which) {
            (void)which;
            NSString *text = [NSString stringWithContentsOfFile:[YZSafariData stringByAppendingPathComponent:@"test.txt"] encoding:NSUTF8StringEncoding error:NULL];
            NSURL *url = [NSURL URLWithString:[text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]];
            id browser = [[(id)[UIApplication sharedApplication] browserControllers] firstObject];
            if (url)
                [browser goToURL:url];
        });
    }
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:[YZSafariWatcher class] selector:@selector(memory) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    [center addObserver:[YZSafariWatcher class] selector:@selector(background) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [center addObserver:[YZSafariWatcher class] selector:@selector(foreground) name:UIApplicationWillEnterForegroundNotification object:nil];
    [pool drain];
}
