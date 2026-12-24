#import "../app/YZCompat.h"
#import "YZSafari10.h"
#import "../app/YZSettings.h"
#import "../app/YZStrings.h"
#import "../app/YZSceneView.h"
#import "../app/YZSheets.h"
#import "../app/YZMediaPlayer.h"
#import "../app/YZVideoController.h"
#import "../app/YZLocation.h"
#import "../app/YZCertificates.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <sys/stat.h>

// the most entries the list of a new core is filled with, it holds 32 itself
static const int YZSeedLimit = 24;

id YZIvar(id object, const char *name) {
    Ivar ivar = object ? class_getInstanceVariable(object_getClass(object), name) : NULL;
    return ivar ? object_getIvar(object, ivar) : nil;
}

void YZSetFlag(id object, const char *name, BOOL value) {
    Ivar ivar = object ? class_getInstanceVariable(object_getClass(object), name) : NULL;
    if (ivar)
        *((BOOL *)((char *)object + ivar_getOffset(ivar))) = value;
}

BOOL YZSafariHandlesURL(NSURL *url) {
    NSString *scheme = [[url scheme] lowercaseString];
    return ([scheme isEqualToString:@"http"] || [scheme isEqualToString:@"https"]) && [[url host] length];
}

NSString *YZSafariText(NSString *english) {
    static NSDictionary *german;
    static BOOL looked;
    if (!looked) {
        looked = YES;
        NSArray *languages = [NSLocale preferredLanguages];
        if ([languages count] && [[languages objectAtIndex:0] hasPrefix:@"de"])
            german = [[NSDictionary alloc] initWithObjectsAndKeys:@"Öffnen", @"Open", @"In neuem Tab öffnen", @"Open in New Page", @"Kopieren", @"Copy",
                @"Bild sichern", @"Save Image", @"Abbrechen", @"Cancel", @"Erlauben", @"Allow", @"Nicht erlauben", @"Don’t Allow", @"Anmelden", @"Log In",
                @"Große Skripte erlauben", @"Allow Large Scripts", @"Große Skripte aus", @"Large Scripts Off",
                @"Diese Seite bleibt ohne ihre großen Skripte leer. Sie brauchen viel Speicher und machen das iPhone langsam.",
                @"This page stays empty without its large scripts. They need a lot of memory and make the iPhone slow.",
                @"Seite kann nicht geöffnet werden", @"Cannot Open Page", @"Darf diese Website deinen aktuellen Ort verwenden?",
                @"May this website use your current location?", @"Keine App auf diesem iPhone öffnet diese Datei.", @"No app on this iPhone opens this file.",
                @"Serveridentität kann nicht überprüft werden", @"Cannot Verify Server Identity", @"Fortfahren", @"Continue",
                @"Safari kann die Identität von „%@“ nicht überprüfen. Möchtest du trotzdem fortfahren?", @"Safari can’t verify the identity of “%@”. Would you like to continue anyway?",
                @"Safari kann die Seite nicht öffnen, da der Server nicht gefunden werden kann.", @"Safari cannot open the page because the server cannot be found.",
                @"Safari kann die Seite nicht öffnen, da keine Verbindung zum Server aufgebaut werden konnte.", @"Safari cannot open the page because it could not connect to the server.",
                @"Safari kann die Seite nicht öffnen, da der Server nicht mehr reagiert.", @"Safari could not open the page because the server stopped responding.",
                @"Safari kann die Seite nicht öffnen, da keine sichere Verbindung zum Server aufgebaut werden konnte.", @"Safari cannot open the page because it could not establish a secure connection to the server.",
                @"Safari kann die Seite nicht öffnen, da die Netzwerkverbindung unterbrochen wurde.", @"Safari cannot open the page because the network connection was lost.",
                @"OK", @"OK", nil];
    }
    NSString *text = [german objectForKey:english];
    return text ? text : english;
}

static CGRect YZKeyboardFrame;
static CFMutableArrayRef YZPages;
static char YZPageKey;
static CADisplayLink *YZLink;

@interface YZSafariPage () <YZPageViewDelegate, YZVideoControllerDelegate, UIActionSheetDelegate, UIAlertViewDelegate, UIDocumentInteractionControllerDelegate, UIGestureRecognizerDelegate> {
    // the web view owns the page, so it is not retained
    UIView *_web;
    yozora_core *_core;
    YZPageView *_view;
    UIEdgeInsets _insets;
    BOOL _shown;
    BOOL _hasScene;
    BOOL _parked;
    BOOL _parking;
    BOOL _dropped;
    // what waits for the core that is being made
    void (^_pending)(void);
    BOOL _creating;
    CFTimeInterval _parkedAt;
    CFTimeInterval _lastScene;
    CGSize _coreSize;
    float _coreRaster;
    int _restoreScroll;
    int _row;
    // the bars of Safari follow a finger on the page
    BOOL _draggingBars;
    CGFloat _barsOffset;
    int _flingRow;
    // what Safari was told last
    BOOL _loading;
    BOOL _committed;
    BOOL _secure;
    BOOL _back;
    BOOL _forward;
    double _progress;
    int _state;
    NSString *_url;
    NSString *_desktopHost;
    NSString *_title;
    NSURL *_target;
    // the list of the tab, and where the list of the core lies in it
    NSMutableArray *_items;
    int _index;
    int _goingTo;
    unsigned _historySerial;
    int _base;
    int _entries;
    int _current;
    BOOL _reportedEmpty;
    // the search: 1 the places are counted, 2 one of them is asked for
    NSString *_findText;
    int _findAsked;
    BOOL _finding;
    // questions of the page
    UIAlertView *_alert;
    int _alertKind;
    unsigned _alertID;
    NSString *_refused; // the address whose certificate the question is about
    int _held; // window.orientation of the page + 1, 0 before the first size
    UIActionSheet *_sheet;
    NSString *_sheetLink;
    NSString *_sheetImage;
    YZSheet *_control;
    YZFilePicker *_picker;
    NSMutableDictionary *_players;
    YZVideoController *_video;
    unsigned _leavingVideo;
    YZLocation *_location;
    NSMutableSet *_photos;
    UIDocumentInteractionController *_opener;
    BOOL _popup;
    // only compared with the open tabs, it may be gone
    id _openedFrom;
    BOOL _fetching;
}
- (id)initWithView:(UIView *)web;
- (id)document;
- (BOOL)wantsScripts;
- (id)browser;
- (void)pumpAtTime:(CFTimeInterval)time;
- (void)layout;
- (void)updateShown;
- (void)destroyCore;
- (void)drop;
- (void)takeCore:(yozora_core *)core;
- (void)seedHistory;
- (void)keepRow:(int)row;
- (void)tellLoading:(NSURL *)url;
- (void)wake;
- (void)dismissVideoAnimated:(BOOL)animated;
- (void)finishLoadingFailed:(BOOL)failed;
- (void)tell:(NSString *)message;
- (void)askKind:(int)kind title:(NSString *)title message:(NSString *)message confirm:(NSString *)confirm;
- (void)loadFailed;
- (void)watchQuestions;
- (void)watchControls;
- (void)watchDownloads;
- (void)openFile:(NSString *)path;
- (void)updateFind;
- (void)followState;
- (void)openPopup:(yozora_core *)popup;
- (void)offerHit:(const yozora_hit *)hit;
- (void)handleMedia:(const yozora_media_request *)request;
- (BOOL)busy;
@end

enum { YZAlertAuth = 1, YZAlertPlace, YZAlertScripts, YZAlertFailure, YZAlertScript, YZAlertCertificate };

#pragma mark the list of a tab

@implementation YZSafariItem
@synthesize URL = _url, title = _title, row = _row;
+ (YZSafariItem *)itemWithURL:(NSURL *)url title:(NSString *)title {
    YZSafariItem *item = [[[YZSafariItem alloc] init] autorelease];
    item.URL = url;
    item.title = title ? title : @"";
    return item;
}
- (void)dealloc {
    [_url release];
    [_title release];
    [_sharedLink release];
    [_document release];
    [super dealloc];
}
- (NSURL *)initialURL { return _url; }
- (int)safari_bookmarkID { return _bookmark; }
- (void)safari_setBookmarkID:(int)value { _bookmark = value; }
- (id)safari_sharedLinkUniqueIdentifier { return _sharedLink; }
- (void)safari_setSharedLinkUniqueIdentifier:(id)value {
    [value retain];
    [_sharedLink release];
    _sharedLink = value;
}
- (id)safari_quickLookDocument { return _document; }
- (void)safari_setQuickLookDocument:(id)value {
    [value retain];
    [_document release];
    _document = value;
}
- (BOOL)safari_navigationSnapshotRequiresBars { return _bars; }
- (void)safari_setNavigationSnapshotRequiresBars:(BOOL)value { _bars = value; }
- (id)_sf_securityInfo { return nil; }
- (void)_sf_setSecurityInfo:(id)value { (void)value; }
@end

@implementation YZSafariList
- (id)initWithItems:(NSArray *)items current:(NSInteger)current {
    self = [super init];
    if (self) {
        _items = [items copy];
        _current = current;
    }
    return self;
}
- (void)dealloc {
    [_items release];
    [super dealloc];
}
- (id)itemAtIndex:(NSInteger)offset {
    NSInteger index = _current + offset;
    return index >= 0 && index < (NSInteger)[_items count] ? [_items objectAtIndex:index] : nil;
}
- (id)currentItem { return [self itemAtIndex:0]; }
- (id)backItem { return [self itemAtIndex:-1]; }
- (id)forwardItem { return [self itemAtIndex:1]; }
- (NSArray *)backList { return _current > 0 ? [_items subarrayWithRange:NSMakeRange(0, _current)] : [NSArray array]; }
- (NSArray *)forwardList {
    NSInteger from = _current + 1, count = (NSInteger)[_items count];
    return from > 0 && from < count ? [_items subarrayWithRange:NSMakeRange(from, count - from)] : [NSArray array];
}
- (void)removeItem:(id)item { (void)item; }
- (void)_removeAllItems { }
- (void)_clear { }
@end

// what the history of Safari reads about a visit
@interface YZSafariVisit : NSObject {
    NSURLRequest *_request;
    NSString *_title;
}
@end
@implementation YZSafariVisit
- (id)initWithURL:(NSURL *)url title:(NSString *)title {
    self = [super init];
    if (self) {
        _request = [[NSURLRequest alloc] initWithURL:url];
        _title = [title copy];
    }
    return self;
}
- (void)dealloc {
    [_request release];
    [_title release];
    [super dealloc];
}
- (NSURLRequest *)originalRequest { return _request; }
- (NSURL *)destinationURL { return [_request URL]; }
- (NSURLResponse *)response { return nil; }
- (NSString *)title { return _title; }
@end

#pragma mark what is kept of a tab

NSArray *YZSafariStateItems(NSData *data, NSInteger *current) {
    *current = -1;
    if ([data length] < 5)
        return nil;
    id state = [NSPropertyListSerialization propertyListWithData:[data subdataWithRange:NSMakeRange(4, [data length] - 4)] options:0 format:NULL error:NULL];
    id history = [state isKindOfClass:[NSDictionary class]] ? [state objectForKey:@"SessionHistory"] : nil;
    id entries = [history isKindOfClass:[NSDictionary class]] ? [history objectForKey:@"SessionHistoryEntries"] : nil;
    if (![entries isKindOfClass:[NSArray class]] || ![entries count])
        return nil;
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *entry in entries) {
        NSString *address = [entry isKindOfClass:[NSDictionary class]] ? [entry objectForKey:@"SessionHistoryEntryURL"] : nil;
        NSURL *url = [address isKindOfClass:[NSString class]] ? [NSURL URLWithString:address] : nil;
        [items addObject:[YZSafariItem itemWithURL:url ? url : [NSURL URLWithString:@"about:blank"] title:[entry objectForKey:@"SessionHistoryEntryTitle"]]];
    }
    NSInteger index = [[history objectForKey:@"SessionHistoryCurrentIndex"] integerValue];
    *current = MIN(MAX((NSInteger)0, index), (NSInteger)[items count] - 1);
    return items;
}

#pragma mark the pages of the process

@interface YZSafariLink : NSObject
+ (void)fire:(CADisplayLink *)link;
+ (void)keyboardShown:(NSNotification *)note;
+ (void)keyboardHidden:(NSNotification *)note;
@end

@implementation YZSafariLink
+ (void)fire:(CADisplayLink *)link {
    static CFTimeInterval watched;
    if (link.timestamp - watched > 1) {
        watched = link.timestamp;
        if (yozora_watch_memory())
            [YZSafariPage releaseMemory];
    }
    BOOL busy = NO;
    NSArray *pages = [YZSafariPage pages];
    for (YZSafariPage *page in pages)
        [page updateShown];
    for (YZSafariPage *page in pages) {
        [page pumpAtTime:link.timestamp];
        busy = busy || (page.shown && [page busy]);
    }
    static CFTimeInterval lastBusy;
    if (busy)
        lastBusy = link.timestamp;
    // a page that rests is looked at less often. a finger ends that at once
    NSInteger interval = busy ? 1 : link.timestamp - lastBusy < 1 ? 3 : 5;
    if (link.frameInterval != interval)
        link.frameInterval = interval;
}
+ (void)keyboardShown:(NSNotification *)note { YZKeyboardFrame = [[[note userInfo] objectForKey:UIKeyboardFrameEndUserInfoKey] CGRectValue]; }
+ (void)keyboardHidden:(NSNotification *)note {
    (void)note;
    YZKeyboardFrame = CGRectZero;
}
@end

static BOOL YZEnsureFolder(NSString *path) {
    NSDictionary *mode = [NSDictionary dictionaryWithObject:[NSNumber numberWithUnsignedShort:0700] forKey:NSFilePosixPermissions];
    NSError *error = nil;
    if ([[NSFileManager defaultManager] createDirectoryAtPath:path withIntermediateDirectories:YES attributes:mode error:&error]) {
        chmod([path fileSystemRepresentation], 0700);
        return YES;
    }
    NSLog(@"webkit10: no folder %@: %@", path, error);
    return NO;
}

static void YZApplySettings(void) {
    // the switch of Safari for JavaScript and its private tabs count for this engine too
    YZSafariPage *any = [[YZSafariPage pages] lastObject];
    id browser = [any browser];
    BOOL scripts = any ? [any wantsScripts] : YES;
    [[NSUserDefaults standardUserDefaults] setBool:scripts forKey:@"YZJavascript"];
    [YZSettings applyToCore];
    if (!browser)
        return;
    BOOL private = [browser isPrivateBrowsingEnabled];
    if ((yozora_private_session() != 0) != private) {
        for (YZSafariPage *page in [YZSafariPage pages])
            [page drop];
        yozora_set_private_session(private);
        if (!private)
            yozora_clear_private_session();
    }
}

static void YZStartEngine(void) {
    static BOOL started;
    if (started)
        return;
    started = YES;
    yozora_dialogs_enable(1);
    char error[256] = { 0 };
    if (YZEnsureFolder(YZSafariData) && !yozora_set_site_data([YZSafariData fileSystemRepresentation], error, sizeof error))
        NSLog(@"webkit10: cookies are kept in memory only: %s", error);
    NSString *pages = [YZSafariData stringByAppendingPathComponent:@"Pages"], *scripts = [YZSafariData stringByAppendingPathComponent:@"Scripts"];
    if (YZEnsureFolder(pages) && !yozora_set_http_cache([pages fileSystemRepresentation], 64 * 1024 * 1024, error, sizeof error))
        NSLog(@"webkit10: no page cache: %s", error);
    if (YZEnsureFolder(scripts) && !yozora_set_bytecode_cache([scripts fileSystemRepresentation], 64 * 1024 * 1024, error, sizeof error))
        NSLog(@"webkit10: no script cache: %s", error);
    // files of the last run were shown and are not needed again
    NSString *files = [YZSafariData stringByAppendingPathComponent:@"Downloads"];
    [[NSFileManager defaultManager] removeItemAtPath:files error:NULL];
    yozora_downloads_set_directory([files fileSystemRepresentation]);
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:[YZSafariLink class] selector:@selector(keyboardShown:) name:UIKeyboardWillShowNotification object:nil];
    [center addObserver:[YZSafariLink class] selector:@selector(keyboardHidden:) name:UIKeyboardWillHideNotification object:nil];
    YZLink = [[CADisplayLink displayLinkWithTarget:[YZSafariLink class] selector:@selector(fire:)] retain];
    [YZLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

@implementation YZSafariPage

@synthesize loading = _loading, secure = _secure, progress = _progress;

+ (NSArray *)pages {
    NSMutableArray *pages = [NSMutableArray array];
    for (CFIndex i = 0; YZPages && i < CFArrayGetCount(YZPages); ++i)
        [pages addObject:(id)CFArrayGetValueAtIndex(YZPages, i)];
    return pages;
}

+ (YZSafariPage *)pageOfView:(id)view { return view ? objc_getAssociatedObject(view, &YZPageKey) : nil; }

+ (YZSafariPage *)shownPageOfBrowser:(id)browser {
    YZSafariPage *page = [self pageOfView:[[[browser tabController] activeTabDocument] webView]];
    return page.shown ? page : nil;
}

+ (YZSafariPage *)activePage {
    for (YZSafariPage *page in [self pages]) {
        if (page.shown)
            return page;
    }
    return nil;
}

+ (YZSafariPage *)takeOverView:(id)view {
    YZSafariPage *page = [self pageOfView:view];
    if (page || !view)
        return page;
    YZStartEngine();
    page = [[YZSafariPage alloc] initWithView:view];
    objc_setAssociatedObject(view, &YZPageKey, page, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [page release];
    return page;
}

+ (void)leaveView:(id)view {
    YZSafariPage *page = [[self pageOfView:view] retain];
    if (!page)
        return;
    objc_setAssociatedObject(view, &YZPageKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [page->_view removeFromSuperview];
    page->_shown = NO;
    page->_web = nil;
    [page destroyCore];
    [page release];
}

+ (void)releaseMemory {
    YZSafariPage *active = [self activePage];
    for (YZSafariPage *page in [self pages]) {
        if (page != active)
            [page drop];
    }
    if (active)
        yozora_release_memory_async();
}

+ (void)enterBackground {
    YZLink.paused = YES;
    yozora_set_background(1);
    if (![[self pages] count])
        return;
    // the flushes wait for the core thread, which may sit in a script: not on the main thread, which has to answer the system in time
    UIApplication *application = [UIApplication sharedApplication];
    __block UIBackgroundTaskIdentifier task = UIBackgroundTaskInvalid;
    void (^finish)(void) = [[^{
        if (task != UIBackgroundTaskInvalid) {
            UIBackgroundTaskIdentifier ended = task;
            task = UIBackgroundTaskInvalid;
            [application endBackgroundTask:ended];
        }
    } copy] autorelease];
    task = [application beginBackgroundTaskWithExpirationHandler:finish];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        yozora_flush_http_cache();
        yozora_flush_bytecode_cache();
        // the page of a big site leaves hundreds of megabytes of garbage and decoded pictures. the other apps get them, and safari is not the
        // first that the system ends. the thread still takes this while it is paused, and the flush after it waits until it is done
        yozora_release_memory_async();
        yozora_flush_site_data();
        dispatch_async(dispatch_get_main_queue(), finish);
    });
}

+ (void)leaveBackground {
    [self settingsChanged];
    yozora_set_background(0);
    YZLink.paused = NO;
}

+ (void)settingsChanged {
    if (!YZLink)
        return;
    YZSafariReloadSettings();
    YZApplySettings();
}

- (id)initWithView:(UIView *)web {
    self = [super init];
    if (!self)
        return nil;
    _web = web;
    if (!YZPages)
        YZPages = CFArrayCreateMutable(NULL, 0, NULL);
    CFArrayAppendValue(YZPages, self);
    _items = [[NSMutableArray alloc] init];
    _index = _goingTo = -1;
    Ivar ivar = class_getInstanceVariable(object_getClass(web), "_obscuredInsets");
    if (ivar)
        _insets = *(UIEdgeInsets *)((char *)web + ivar_getOffset(ivar));
    _view = [[YZPageView alloc] initWithFrame:web.bounds];
    _view.delegate = self;
    _view.hidden = YES;
    UIScreenEdgePanGestureRecognizer *edges[2];
    for (int side = 0; side < 2; ++side) {
        edges[side] = [[[UIScreenEdgePanGestureRecognizer alloc] initWithTarget:self action:@selector(edgePan:)] autorelease];
        edges[side].edges = side ? UIRectEdgeRight : UIRectEdgeLeft;
        edges[side].delegate = self;
        for (UIGestureRecognizer *other in _view.gestureRecognizers) {
            if ([other isKindOfClass:[UIPanGestureRecognizer class]] && ![other isKindOfClass:[UIScreenEdgePanGestureRecognizer class]])
                [other requireGestureRecognizerToFail:edges[side]];
        }
        [_view addGestureRecognizer:edges[side]];
    }
    [_web addSubview:_view];
    return self;
}

- (void)dealloc {
    _web = nil;
    [self destroyCore];
    CFIndex index = CFArrayGetFirstIndexOfValue(YZPages, CFRangeMake(0, CFArrayGetCount(YZPages)), self);
    if (index != kCFNotFound)
        CFArrayRemoveValueAtIndex(YZPages, index);
    _view.delegate = nil;
    [_view removeFromSuperview];
    [_view release];
    [_desktopHost release];
    [_url release];
    [_title release];
    [_target release];
    [_items release];
    [_refused release];
    [_findText release];
    [_photos release];
    [_sheetLink release];
    [_sheetImage release];
    _opener.delegate = nil;
    [_opener release];
    [super dealloc];
}

- (id)document { return _web ? [NSClassFromString(@"TabDocument") tabDocumentForWKWebView:_web] : nil; }
- (id)browser {
    id browser = YZIvar([self document], "_browserController");
    return browser ? browser : [[(id)[UIApplication sharedApplication] browserControllers] lastObject];
}
- (BOOL)wantsScripts { return _web ? [[[(id)_web configuration] preferences] javaScriptEnabled] : YES; }
- (UIViewController *)root { return [[self browser] rootViewController]; }
- (UIView *)host_view { return [self root].view; }

- (void)tellWeb:(NSString *)key change:(void (^)(void))change {
    [_web willChangeValueForKey:key];
    change();
    [_web didChangeValueForKey:key];
}

#pragma mark the core

// the list of the tab goes into the new core, so back and forward work in it from the start
- (void)seedHistory {
    _entries = 0;
    _current = 0;
    _base = _index + 1;
    if (_index < 0 || !YZSafariHandlesURL([[_items objectAtIndex:_index] URL]))
        return;
    int first = _index, last = _index;
    while (first > 0 && _index - first < YZSeedLimit / 2 && YZSafariHandlesURL([[_items objectAtIndex:first - 1] URL]))
        --first;
    while (last + 1 < (int)[_items count] && last - _index < YZSeedLimit / 2 && YZSafariHandlesURL([[_items objectAtIndex:last + 1] URL]))
        ++last;
    const char *urls[YZSeedLimit + 2];
    int count = 0;
    for (int i = first; i <= last; ++i)
        urls[count++] = [[[[_items objectAtIndex:i] URL] absoluteString] UTF8String];
    yozora_core_seed_history(_core, urls, count, _index - first);
    _base = first;
    _entries = count;
    _current = _index - first;
}

// the core thread may be busy with another page, so the core is made in the background and the work runs when it is there
- (void)withCore:(void (^)(void))work {
    if (_core) {
        work();
        return;
    }
    // a switch to private browsing lets go of every page, so it comes before this one waits
    YZApplySettings();
    [_pending release];
    _pending = [work copy];
    if (_creating)
        return;
    _creating = YES;
    NSString *fonts = [YZSafariResources stringByAppendingPathComponent:@"fonts"], *roots = [YZCertificates rootsPath];
    [self retain];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
        NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
        char error[256] = { 0 };
        yozora_core *core = yozora_core_create([fonts fileSystemRepresentation], [roots fileSystemRepresentation], error, sizeof error);
        if (!core)
            NSLog(@"webkit10: no core: %s", error);
        dispatch_async(dispatch_get_main_queue(), ^{
            [self coreMade:core];
            [self release];
        });
        [pool drain];
    });
}

- (void)coreMade:(yozora_core *)core {
    _creating = NO;
    void (^work)(void) = [_pending autorelease];
    _pending = nil;
    if (!core) {
        if (work && _loading)
            [self finishLoadingFailed:YES];
        return;
    }
    // the tab was closed or got a page of its own meanwhile
    if (!work || _core) {
        yozora_core_destroy_async(core);
        return;
    }
    [self takeCore:core];
    work();
}

- (void)takeCore:(yozora_core *)core {
    _core = core;
    _parked = _parking = _dropped = NO;
    // a new tab slides in before it is shown, it does not rest yet
    _parkedAt = CACurrentMediaTime();
    _hasScene = NO;
    _state = YOZORA_LOAD_IDLE;
    _historySerial = yozora_core_history_serial(core);
    _row = 0;
    _coreSize = CGSizeZero;
    _view.core = _core;
    if (_desktopHost)
        yozora_core_set_desktop(_core, 1);
    [self seedHistory];
    [self layout];
}

- (void)closeQuestions {
    yozora_core_drop_dialog(_core);
    _alert.delegate = nil;
    [_alert dismissWithClickedButtonIndex:_alert.cancelButtonIndex animated:NO];
    [_alert release];
    _alert = nil;
    _sheet.delegate = nil;
    [_sheet dismissWithClickedButtonIndex:_sheet.cancelButtonIndex animated:NO];
    [_sheet release];
    _sheet = nil;
    if (_control) {
        _control.onCancel = nil;
        _control.onDone = nil;
        [_control dismissAnimated:NO];
        [_control release];
        _control = nil;
    }
    if (_picker) {
        YZFilePicker *picker = _picker;
        _picker = nil;
        [picker cancel];
        [picker release];
    }
}

- (void)destroyCore {
    if (_pending) {
        [_pending release];
        _pending = nil;
        if (_loading)
            [self finishLoadingFailed:NO];
    }
    if (!_core)
        return;
    [self closeQuestions];
    [self dismissVideoAnimated:NO];
    [_location detachCore:_core];
    [_location release];
    _location = nil;
    [_view stopFling];
    // a page that comes back is loaded again and goes to where it stood
    if (!_restoreScroll)
        _restoreScroll = yozora_core_scroll_y(_core);
    [self keepRow:_restoreScroll];
    for (YZMediaPlayer *player in [_players allValues])
        [player shutDown];
    [_players release];
    _players = nil;
    [_view clearFrame];
    _view.core = NULL;
    yozora_core *core = _core;
    _core = NULL;
    _hasScene = NO;
    _finding = 0;
    if (_loading)
        [self finishLoadingFailed:NO];
    yozora_core_destroy_async(core);
}

// the tab gives its page back. safari does not notice, so it is loaded again when the tab is seen
- (void)drop {
    if (_core || _pending)
        _dropped = YES;
    [self destroyCore];
}

- (BOOL)shown { return _shown && _core; }
- (NSURL *)committedURL { return _index >= 0 ? [[_items objectAtIndex:_index] URL] : nil; }
- (NSURL *)URL { return _loading && _target ? _target : [_url length] ? [NSURL URLWithString:_url] : [self committedURL]; }
- (NSString *)title { return _title ? _title : @""; }
- (NSString *)host { return [[self URL] host]; }

#pragma mark loading

- (void)setProgress:(double)progress {
    if (fabs(progress - _progress) < 0.001)
        return;
    [self tellWeb:@"estimatedProgress" change:^{ _progress = progress; }];
}

- (void)tellLoading:(NSURL *)url {
    // safari hands the address to its check for bad sites, which dies on none
    if (!url && ![self URL])
        url = [NSURL URLWithString:@"about:blank"];
    if (url && ![url isEqual:_target]) {
        [self tellWeb:@"URL" change:^{
            [_target release];
            _target = [url retain];
        }];
    }
    if (_loading)
        return;
    _loading = YES;
    _committed = NO;
    _reportedEmpty = NO;
    _progress = 0.05;
    [_web willChangeValueForKey:@"_networkRequestsInProgress"];
    [_web didChangeValueForKey:@"_networkRequestsInProgress"];
    [[_web navigationDelegate] webView:_web didStartProvisionalNavigation:nil];
}

- (void)finishLoadingFailed:(BOOL)failed {
    if (!_loading)
        return;
    [self setProgress:failed ? 0 : 1];
    [self tellWeb:@"_networkRequestsInProgress" change:^{ _loading = NO; }];
    [self tellWeb:@"URL" change:^{
        [_target release];
        _target = nil;
    }];
    id delegate = [_web navigationDelegate];
    if (failed)
        [delegate webView:_web didFailProvisionalNavigation:nil withError:[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCannotFindHost userInfo:nil]];
    else
        [delegate webView:_web didFinishNavigation:nil];
    if (!failed && _core)
        YZSafariReaderLookAt(self);
}

- (void)loadURL:(NSURL *)url {
    _restoreScroll = 0;
    _goingTo = -1;
    url = [[url retain] autorelease];
    if (_desktopHost && ![_desktopHost isEqualToString:[url host]]) {
        [_desktopHost release];
        _desktopHost = nil;
        yozora_core_set_desktop(_core, 0);
    }
    [self tellLoading:url];
    [self withCore:^{
        [self wake];
        char error[256] = { 0 };
        if (!yozora_core_load(_core, [[url absoluteString] UTF8String], error, sizeof error)) {
            [self finishLoadingFailed:YES];
            [self tell:YZTCore([NSString stringWithUTF8String:error])];
        }
    }];
}

- (BOOL)canGo:(int)offset {
    int index = _index + offset;
    return _index >= 0 && index >= 0 && index < (int)[_items count];
}

- (void)go:(int)offset {
    if ([self canGo:offset])
        [self goToItem:[_items objectAtIndex:_index + offset]];
}

- (void)goToItem:(id)item {
    NSUInteger index = [_items indexOfObjectIdenticalTo:item];
    if (index == NSNotFound)
        return;
    NSURL *url = [item URL];
    int entry = (int)index - _base;
    BOOL reachable = _core && entry >= 0 && entry < _entries;
    if (!reachable) {
        int scroll = _core ? 0 : _restoreScroll;
        [self destroyCore];
        _restoreScroll = (int)index == _index && scroll ? scroll : [(YZSafariItem *)item row];
        _goingTo = -1;
        _index = (int)index;
        [self tellBackForward];
    } else
        _goingTo = (int)index;
    [self tellLoading:url];
    [self withCore:^{
        [self wake];
        yozora_core_go(_core, reachable ? entry - _current : 0);
    }];
}

- (void)reload {
    if (_pending)
        return;
    if (!_core) {
        if (_index >= 0)
            [self goToItem:[_items objectAtIndex:_index]];
        return;
    }
    [self wake];
    if (yozora_core_reload(_core))
        [self tellLoading:nil];
}

- (void)requestDesktopSite {
    [_desktopHost release];
    _desktopHost = [[self host] copy];
    if (!_core)
        return;
    [self wake];
    yozora_core_set_desktop(_core, 1);
    [self reload];
}
- (BOOL)desktop { return _desktopHost != nil; }

- (void)stop {
    if (_core)
        yozora_core_stop(_core);
    else
        [self destroyCore];
}

- (void)runScript:(NSString *)source completion:(void (^)(id, NSError *))completion {
    yozora_core *core = _core;
    completion = [[completion copy] autorelease];
    if (!core) {
        if (completion)
            completion(nil, nil);
        return;
    }
    [self retain];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        free(yozora_core_run_script(core, [source UTF8String]));
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion)
                completion(nil, nil);
            [self release];
        });
    });
}

- (void)ask:(char *(^)(yozora_core *))question completion:(void (^)(NSString *))completion {
    yozora_core *core = _core;
    if (!core) {
        completion(nil);
        return;
    }
    [self retain];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        char *answer = question(core);
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(answer ? [NSString stringWithUTF8String:answer] : nil);
            free(answer);
            [self release];
        });
    });
}
- (void)evaluate:(NSString *)source completion:(void (^)(NSString *))completion {
    [self ask:^char *(yozora_core *core) { return yozora_core_run_script(core, [source UTF8String]); } completion:completion];
}
- (void)readArticle:(void (^)(NSString *))completion {
    [self ask:^char *(yozora_core *core) { return yozora_core_reader_page(core, "{\"theme\":\"light\"}"); } completion:completion];
}

#pragma mark the list of the tab

- (YZSafariList *)list { return [[[YZSafariList alloc] initWithItems:_items current:_index] autorelease]; }

- (void)tellBackForward {
    BOOL back = [self canGo:-1], forward = [self canGo:1];
    if (back != _back)
        [self tellWeb:@"canGoBack" change:^{ _back = back; }];
    if (forward != _forward)
        [self tellWeb:@"canGoForward" change:^{ _forward = forward; }];
}

- (void)keepRow:(int)row {
    int index = _base + _current;
    if (_entries && index >= 0 && index < (int)[_items count])
        [(YZSafariItem *)[_items objectAtIndex:index] setRow:row];
}

// the list of the core is copied into the list of the tab, which Safari saves and shows
- (void)syncHistory {
    // read before the serial, so it is never the row of the page after
    int row = yozora_core_scroll_y(_core);
    unsigned serial = yozora_core_history_serial(_core);
    const char *text = _state == YOZORA_LOAD_COMPLETE ? yozora_core_url(_core) : NULL;
    NSString *shown = _index >= 0 ? [[[_items objectAtIndex:_index] URL] absoluteString] : nil;
    // a page that changes its address by script does it in the entry it stands on
    BOOL moved = text && *text && _entries && !(shown && !strcmp(text, [shown UTF8String]));
    if (serial == _historySerial)
        _row = row;
    if (serial == _historySerial && !moved)
        return;
    BOOL committed = serial != _historySerial;
    _historySerial = serial;
    static char *buffer;
    static const size_t capacity = 33 * 4096;
    if (!buffer && !(buffer = malloc(capacity)))
        return;
    int entry = 0;
    int count = yozora_core_history(_core, buffer, capacity, &entry);
    if (count <= 0 || entry >= count)
        return;
    NSMutableArray *urls = [NSMutableArray array];
    const char *next = buffer;
    for (int i = 0; i < count; ++i, next += strlen(next) + 1) {
        NSString *address = i == entry && text && *text ? [NSString stringWithUTF8String:text] : [NSString stringWithUTF8String:next];
        NSURL *url = address ? [NSURL URLWithString:address] : nil;
        [urls addObject:url ? url : [NSURL URLWithString:@"about:blank"]];
    }
    int goal = _base + entry;
    BOOL known = committed && _entries && entry != _current && (entry < _current || _goingTo == goal);
    if (committed && _entries && entry != _current) {
        // a page that was left before it got to its place keeps that place
        [self keepRow:_restoreScroll ? _restoreScroll : _row];
        // only a way back ends at a lower place, a new page and a way forward both go up
        _restoreScroll = known && goal < (int)[_items count] ? [(YZSafariItem *)[_items objectAtIndex:goal] row] : 0;
    }
    if (committed)
        _goingTo = -1;
    _entries = count;
    _current = entry;
    if (_base > (int)[_items count])
        _base = goal = (int)[_items count], goal += entry;
    for (int i = 0; i < count; ++i) {
        NSURL *url = [urls objectAtIndex:i];
        NSUInteger place = _base + i;
        if (place >= [_items count])
            [_items addObject:[YZSafariItem itemWithURL:url title:nil]];
        else if (![[[_items objectAtIndex:place] URL] isEqual:url]) {
            if (committed && i == entry && !known)
                [_items replaceObjectAtIndex:place withObject:[YZSafariItem itemWithURL:url title:nil]];
            else
                [(YZSafariItem *)[_items objectAtIndex:place] setURL:url];
        }
    }
    // a new page ends the way forward, also when it is the one that was there
    if (committed && !yozora_core_can_go_forward(_core)) {
        while ((int)[_items count] > _base + count)
            [_items removeLastObject];
    }
    [self tellWeb:@"URL" change:^{ _index = goal; }];
    [self tellBackForward];
    if (committed) {
        _committed = YES;
        id document = [self document];
        [document setSuppressingProgressAnimationForNavigationGesture:NO];
        [[_web navigationDelegate] webView:_web didCommitNavigation:nil];
        if (_shown && !_restoreScroll)
            [[self browser] showBars];
    }
}

- (void)recordVisits {
    yozora_record visit;
    while (yozora_core_take_visit(_core, &visit)) {
        NSURL *url = [NSURL URLWithString:[NSString stringWithUTF8String:visit.url]];
        NSString *title = [NSString stringWithUTF8String:visit.title];
        if (_index >= 0 && [title length])
            [(YZSafariItem *)[_items objectAtIndex:_index] setTitle:title];
        if (!url || yozora_private_session())
            continue;
        id history = [NSClassFromString(@"History") sharedHistory];
        if ([history respondsToSelector:@selector(_webView:didNavigateWithNavigationData:)])
            [history _webView:_web didNavigateWithNavigationData:[[[YZSafariVisit alloc] initWithURL:url title:title] autorelease]];
        if ([title length] && [history respondsToSelector:@selector(_webView:didUpdateHistoryTitle:forURL:)])
            [history _webView:_web didUpdateHistoryTitle:title forURL:url];
    }
}

// how the engine of the system writes an entry without a form, a place or frames. it wants another number for every document and every item
static const unsigned char YZEntryData[] = {
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0xa5, 0x7a, 0xda, 0x44, 0x44, 0x63, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00,
    0xa4, 0x7a, 0xda, 0x44, 0x44, 0x63, 0x06, 0x00, 0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
    0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
};
enum { YZEntryDocument = 24, YZEntryItem = 48 };

- (NSData *)stateData {
    if (_index < 0)
        return nil;
    NSMutableArray *entries = [NSMutableArray array];
    long long number = (long long)([[NSDate date] timeIntervalSince1970] * 1000000);
    for (YZSafariItem *item in _items) {
        NSString *address = [[item URL] absoluteString];
        NSMutableData *entry = [NSMutableData dataWithBytes:YZEntryData length:sizeof YZEntryData];
        ++number;
        memcpy((char *)[entry mutableBytes] + YZEntryItem, &number, sizeof number);
        ++number;
        memcpy((char *)[entry mutableBytes] + YZEntryDocument, &number, sizeof number);
        [entries addObject:[NSDictionary dictionaryWithObjectsAndKeys:address, @"SessionHistoryEntryURL", address, @"SessionHistoryEntryOriginalURL",
                            [item title], @"SessionHistoryEntryTitle", entry, @"SessionHistoryEntryData",
                            [NSNumber numberWithInt:1], @"SessionHistoryEntryShouldOpenExternalURLsPolicyKey", nil]];
    }
    NSDictionary *history = [NSDictionary dictionaryWithObjectsAndKeys:entries, @"SessionHistoryEntries", [NSNumber numberWithInt:_index], @"SessionHistoryCurrentIndex",
                             [NSNumber numberWithInt:1], @"SessionHistoryVersion", nil];
    NSData *body = [NSPropertyListSerialization dataWithPropertyList:[NSDictionary dictionaryWithObjectsAndKeys:history, @"SessionHistory", [NSNumber numberWithInt:24], @"RenderTreeSize", nil]
                                                              format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    if (!body)
        return nil;
    NSMutableData *data = [NSMutableData dataWithBytes:"\0\0\0\2" length:4];
    [data appendData:body];
    return data;
}

- (BOOL)restoreStateData:(NSData *)data navigate:(BOOL)navigate {
    NSInteger current;
    NSArray *items = YZSafariStateItems(data, &current);
    if (!items || current < 0 || !YZSafariHandlesURL([[items objectAtIndex:current] URL]))
        return NO;
    [self destroyCore];
    [_items setArray:items];
    _index = (int)current;
    _restoreScroll = 0;
    NSString *title = [[[items objectAtIndex:current] title] retain];
    [self tellWeb:@"title" change:^{
        [_title release];
        _title = title;
    }];
    [self tellBackForward];
    if (navigate)
        [self reload];
    else
        [self tellWeb:@"URL" change:^{ }];
    return YES;
}

#pragma mark the place in the window

- (void)setInsets:(UIEdgeInsets)insets {
    if (UIEdgeInsetsEqualToEdgeInsets(insets, _insets))
        return;
    _insets = insets;
    [self layout];
}

- (void)tellHeld {
    int held = YZPageDegrees() + 1;
    if (held == _held)
        return;
    _held = held;
    yozora_core_set_orientation(_core, held - 1);
}

- (void)layout {
    CGSize size = _web.bounds.size;
    if (!_core || size.width < 1 || size.height < 1)
        return;
    id browser = [self browser];
    CGFloat least = [browser _navigationBarSquishedHeight], most = [browser _navigationBarDesiredHeight];
    CGFloat left = _insets.left, width = size.width - _insets.left - _insets.right;
    CGRect frame = CGRectMake(left, _insets.top, width, size.height - MIN(least, _insets.top));
    BOOL turned = fabs(_view.frame.size.width - width) >= 1;
    if (!CGRectEqualToRect(_view.frame, frame)) {
        // another width replaces the surfaces, so old pixels must go
        if (turned)
            [_view clearFrame];
        _view.frame = frame;
    }
    // while the bars cover a part of the page it is that much lower, so what it pins to its lower edge is seen. it gets its full height
    // as soon as they move, before the space under them comes into sight
    CGFloat covered = MAX((CGFloat)0, _insets.top - least) + _insets.bottom;
    BOOL moving = covered > 0.5 && covered < most - least + [browser buttonBarHeight] - 0.5;
    CGFloat height = frame.size.height - (moving ? 0 : covered);
    BOOL typing = [_view isFirstResponder];
    if (typing && !CGRectIsEmpty(YZKeyboardFrame) && _web.window) {
        CGRect keys = [_web convertRect:[_web.window convertRect:YZKeyboardFrame fromWindow:nil] fromView:nil];
        height = MIN(height, CGRectGetMinY(keys) - _insets.top);
    }
    height = MAX((CGFloat)80, floor(height));
    float raster = _view.rasterFactor;
    BOOL first = _coreSize.width < 1;
    if (!first && fabs(_coreSize.width - width) < 1 && fabs(_coreSize.height - height) < 1 && raster == _coreRaster) {
        [self tellHeld];
        return;
    }
    // it gets lower only when the finger let go
    if (!first && !turned && raster == _coreRaster && height < _coreSize.height && _view.active)
        return;
    _coreSize = CGSizeMake(width, height);
    _coreRaster = raster;
    float scale = _view.contentScaleFactor;
    yozora_core_resize_display(_core, (unsigned)width, (unsigned)height, scale, scale * raster);
    [self tellHeld];
    if (typing)
        yozora_core_reveal_input(_core);
}

- (void)updateShown {
    id browser = [self browser];
    BOOL shown = _web.window && !_web.hidden && [[browser tabController] activeTabDocument] == [self document];
    // a full screen window over the page (the player, the photos for a file field, a mail) takes the page out of the window. it is still the page
    // the person uses: resting it pauses the film, and giving its memory back loads it anew without the chosen file
    if (!shown && _shown && !_web.window && [self root].presentedViewController && [[browser tabController] activeTabDocument] == [self document])
        return;
    if (shown && _dropped && !_core) {
        _dropped = NO;
        if (!_pending)
            [self reload];
    }
    if (shown == _shown)
        return;
    _shown = shown;
    if (shown) {
        [self wake];
        [browser updateDynamicBarGeometry];
        return;
    }
    _parkedAt = CACurrentMediaTime();
    [_view stopFling];
    if ([_view isFirstResponder])
        [_view resignFirstResponder];
    if (_core)
        [self closeQuestions];
}

- (void)wake {
    if ((!_parked && !_parking) || !_core)
        return;
    _parked = _parking = NO;
    yozora_core_unpark(_core);
}

- (void)tryToPark:(CFTimeInterval)time {
    if (time - _parkedAt < 1)
        return;
    _parkedAt = time;
    yozora_load_state state = yozora_core_state(_core);
    if (state == YOZORA_LOAD_LOADING || (_popup && state == YOZORA_LOAD_IDLE))
        return;
    _parking = YES;
    yozora_core_park(_core);
}

// a tab that is not seen rests, and the oldest ones give their memory back: a phone with 512 MB keeps one besides the open page
- (void)parkAtTime:(CFTimeInterval)time {
    if (_parked)
        return;
    if (!_parking) {
        [self tryToPark:time];
        return;
    }
    int parked = yozora_core_parked(_core);
    if (!parked)
        return;
    _parking = NO;
    _parked = parked > 0;
    if (!_parked) {
        [self drop];
        return;
    }
    NSUInteger limit = [[NSProcessInfo processInfo] physicalMemory] > 700ULL * 1024 * 1024 ? 2 : 1, count = 0;
    YZSafariPage *oldest = nil;
    for (YZSafariPage *page in [YZSafariPage pages]) {
        if (!page->_core || page->_shown)
            continue;
        ++count;
        if (!oldest || page->_parkedAt < oldest->_parkedAt)
            oldest = page;
    }
    if (count > limit)
        [oldest drop];
}

- (BOOL)busy {
    if (!_core)
        return NO;
    return CACurrentMediaTime() - _lastScene < 0.2 || _view.active || _state == YOZORA_LOAD_LOADING || yozora_core_painting(_core);
}

// the core takes a long way in pieces
- (void)scrollTo:(int)row {
    for (int left = row - yozora_core_scroll_y(_core), moved; left; left -= moved) {
        if (!(moved = yozora_core_scroll(_core, left)))
            break;
    }
}

- (void)scrollToTop {
    [_view stopFling];
    // the way back to an old place ends here too
    _restoreScroll = 0;
    if (_core)
        [self scrollTo:0];
    [_view syncScrollOffset];
    [[self browser] showBars];
}

- (UIImage *)pictureOfRect:(CGRect)rect width:(CGFloat)pixels {
    if (!_core || !_hasScene || rect.size.width < 1 || rect.size.height < 1 || pixels < 1)
        return nil;
    CGFloat scale = pixels / rect.size.width;
    CGSize size = CGSizeMake(ceil(pixels), ceil(rect.size.height * scale));
    UIGraphicsBeginImageContextWithOptions(size, YES, 1);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (!context)
        return nil;
    [_view.backgroundColor setFill];
    CGContextFillRect(context, CGRectMake(0, 0, size.width, size.height));
    CGContextScaleCTM(context, scale, scale);
    CGContextTranslateCTM(context, _view.frame.origin.x - rect.origin.x, _view.frame.origin.y - rect.origin.y);
    // the pieces of the page meet without lines between them
    CGContextSetShouldAntialias(context, NO);
    YZRenderLayer(_view.layer, context);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

#pragma mark every frame

- (void)pumpAtTime:(CFTimeInterval)time {
    if (!_core)
        return;
    if (!_shown) {
        // nobody sees its question, and the script that asks holds up the other tabs
        yozora_core_drop_dialog(_core);
        [self parkAtTime:time];
    }
    if (!_core || _parked)
        return;
    [[self retain] autorelease];
    if (_shown) {
        [self layout];
        [self watchQuestions];
        if (!_core)
            return;
        [_view advanceFlingAtTime:time];
        [_view updateInput];
        [self settleBars];
    }
    yozora_media_request media;
    while (yozora_core_take_media(_core, &media))
        [self handleMedia:&media];
    yozora_scene *scene = yozora_core_take_scene(_core);
    if (scene) {
        _lastScene = time;
        [_view showScene:scene];
        yozora_scene_release(scene);
        if (!_hasScene) {
            _hasScene = YES;
            _view.hidden = NO;
            if ([_web respondsToSelector:@selector(setPlaceholderImage:)])
                [_web setPlaceholderImage:nil];
        }
        if (_committed)
            YZSetFlag([self document], "_contentIsReadyForSnapshot", YES);
    } else if (_shown)
        [_view syncScrollOffset];
    [_view showMediaPlayers:[_players allValues] excluding:_video ? _video.mediaID : _leavingVideo];
    if (_shown)
        [_view updateSelection];
    [self followState];
    if (!_core)
        return;
    [self updateFind];
    [self watchDownloads];
    if (_popup && yozora_core_close_requested(_core)) {
        id document = [self document], tabs = [[self browser] tabController];
        // the way back to the page that opened the window, not to the overview
        if (_shown && [[tabs currentTabDocuments] indexOfObjectIdenticalTo:_openedFrom] != NSNotFound)
            [tabs setActiveTabDocument:_openedFrom animated:NO];
        [tabs closeTabDocument:document animated:NO];
    }
}

- (void)followState {
    yozora_load_state state = yozora_core_state(_core);
    const char *url = yozora_core_url(_core), *title = yozora_core_title(_core);
    if (url && *url && !(_url && !strcmp(url, [_url UTF8String]))) {
        NSString *text = [NSString stringWithUTF8String:url];
        if (text) {
            [self tellWeb:@"URL" change:^{
                [_url release];
                _url = [text retain];
            }];
        }
    }
    if (!title)
        title = "";
    if (!_title || strcmp(title, [_title UTF8String])) {
        NSString *text = [NSString stringWithUTF8String:title];
        // an empty title while a page loads keeps the old one on the bar
        if (text && ([text length] || state != YOZORA_LOAD_LOADING)) {
            [self tellWeb:@"title" change:^{
                [_title release];
                _title = [text retain];
            }];
            if (_index >= 0 && _committed && [text length])
                [(YZSafariItem *)[_items objectAtIndex:_index] setTitle:text];
        }
    }
    int before = _state;
    _state = state;
    [self syncHistory];
    if (state == YOZORA_LOAD_LOADING) {
        [self tellLoading:nil];
        if (before != YOZORA_LOAD_LOADING)
            [_view resetZoom];
        [self setProgress:MAX(0.05, yozora_core_progress(_core))];
    } else if (_loading) {
        if (state == YOZORA_LOAD_FAILED)
            [self loadFailed];
        else if (state == YOZORA_LOAD_COMPLETE || before == YOZORA_LOAD_LOADING)
            [self finishLoadingFailed:NO];
    }
    if (!_core)
        return;
    [self recordVisits];
    BOOL secure = yozora_core_is_secure(_core);
    if (secure != _secure)
        [self tellWeb:@"hasOnlySecureContent" change:^{ _secure = secure; }];
    [self restorePlace];
    // told once, a page that stays white looks like a fault otherwise
    if (_shown && !_reportedEmpty && !_alert && state == YOZORA_LOAD_COMPLETE && ![YZSettings largeScripts] && yozora_core_empty_page(_core)) {
        _reportedEmpty = YES;
        [self askKind:YZAlertScripts title:[self host] message:YZSafariText(@"This page stays empty without its large scripts. They need a lot of memory and make the iPhone slow.")
              confirm:YZSafariText(@"Allow")];
    }
}

// as soon as the page is long enough, or has all it gets. a finger on the page ends the wait
- (void)restorePlace {
    if (!_restoreScroll)
        return;
    if (_view.active || _state == YOZORA_LOAD_FAILED) {
        _restoreScroll = 0;
        return;
    }
    int top, bottom;
    yozora_core_scroll_range(_core, &top, &bottom);
    if (bottom < _restoreScroll && _state != YOZORA_LOAD_COMPLETE)
        return;
    [self scrollTo:_restoreScroll];
    _row = yozora_core_scroll_y(_core);
    _restoreScroll = 0;
}

- (void)loadFailed {
    const char *status = yozora_core_status(_core);
    NSString *text = YZTCore([NSString stringWithUTF8String:status ? status : ""]);
    // an address without its www or com is tried in the ways Safari has for it, that begins inside the call
    BOOL others = [YZIvar([self document], "_fallbackURLs") count] > 0;
    [self finishLoadingFailed:YES];
    if (others)
        return;
    switch (yozora_core_page_error(_core)) {
    case YOZORA_PAGE_ERROR_CERTIFICATE:
        [self askAboutCertificate:[NSString stringWithUTF8String:yozora_core_refused_address(_core)]];
        return;
    case YOZORA_PAGE_ERROR_DNS: text = YZSafariText(@"Safari cannot open the page because the server cannot be found."); break;
    case YOZORA_PAGE_ERROR_CONNECTION: text = YZSafariText(@"Safari cannot open the page because it could not connect to the server."); break;
    case YOZORA_PAGE_ERROR_TIMEOUT: text = YZSafariText(@"Safari could not open the page because the server stopped responding."); break;
    case YOZORA_PAGE_ERROR_TLS: text = YZSafariText(@"Safari cannot open the page because it could not establish a secure connection to the server."); break;
    case YOZORA_PAGE_ERROR_INTERRUPTED: text = YZSafariText(@"Safari cannot open the page because the network connection was lost."); break;
    default: break;
    }
    [self tell:text];
}

// a router or a disk at home has a certificate of its own making
- (void)askAboutCertificate:(NSString *)address {
    NSString *host = [[NSURL URLWithString:address] host];
    if (_alert || !_shown || !host)
        return;
    [_refused release];
    _refused = [address copy];
    [self askKind:YZAlertCertificate title:YZSafariText(@"Cannot Verify Server Identity")
          message:[NSString stringWithFormat:YZSafariText(@"Safari can’t verify the identity of “%@”. Would you like to continue anyway?"), host] confirm:YZSafariText(@"Continue")];
}

#pragma mark questions

- (void)askKind:(int)kind title:(NSString *)title message:(NSString *)message confirm:(NSString *)confirm {
    _alertKind = kind;
    _alert = [[UIAlertView alloc] initWithTitle:title message:message delegate:self
                              cancelButtonTitle:YZSafariText(kind == YZAlertFailure ? @"OK" : kind == YZAlertPlace ? @"Don’t Allow" : @"Cancel")
                              otherButtonTitles:confirm, nil];
    if (kind == YZAlertAuth)
        _alert.alertViewStyle = UIAlertViewStyleLoginAndPasswordInput;
    [_alert show];
}

- (void)tell:(NSString *)message {
    if (!_alert && _shown && [message length])
        [self askKind:YZAlertFailure title:YZSafariText(@"Cannot Open Page") message:message confirm:nil];
}

- (void)alertView:(UIAlertView *)alert didDismissWithButtonIndex:(NSInteger)index {
    if (alert != _alert)
        return;
    BOOL confirmed = index != alert.cancelButtonIndex;
    if (_core && _alertKind == YZAlertAuth) {
        NSString *user = [[alert textFieldAtIndex:0] text], *password = [[alert textFieldAtIndex:1] text];
        yozora_core_auth_respond(_core, _alertID, confirmed ? [user ? user : @"" UTF8String] : NULL, confirmed ? [password ? password : @"" UTF8String] : NULL);
    } else if (_core && _alertKind == YZAlertPlace)
        yozora_core_geolocation_answer(_core, _alertID, confirmed);
    else if (_core && _alertKind == YZAlertCertificate && confirmed && yozora_accept_certificate([_refused UTF8String]))
        [self loadURL:[NSURL URLWithString:_refused]];
    else if (_core && _alertKind == YZAlertScripts && confirmed)
        [self toggleLargeScripts];
    else if (_core && _alertKind == YZAlertScript)
        yozora_core_answer_dialog(_core, _alertID, confirmed || alert.numberOfButtons == 1, alert.alertViewStyle == UIAlertViewStylePlainTextInput ? [[[alert textFieldAtIndex:0] text] UTF8String] : NULL);
    [_alert autorelease];
    _alert = nil;
}

- (BOOL)offersLargeScripts {
    return _core && ![YZSettings largeScripts] && [[self host] length]
        && (yozora_core_skipped_scripts(_core) > 0 || yozora_large_scripts_site([[self host] UTF8String]));
}

- (void)toggleLargeScripts {
    const char *host = [[self host] UTF8String];
    if (!host || !_core)
        return;
    yozora_large_scripts_set_site(host, !yozora_large_scripts_site(host));
    [self reload];
}

- (void)watchQuestions {
    char address[4096];
    int universal = 0;
    if (yozora_core_take_external(_core, address, sizeof address, &universal)) {
        if (universal)
            yozora_core_answer_external(_core, 0);
        else {
            NSString *text = [NSString stringWithUTF8String:address];
            // the phone asks before it calls
            if ([[text lowercaseString] hasPrefix:@"tel:"])
                text = [@"telprompt:" stringByAppendingString:[text substringFromIndex:4]];
            NSURL *url = [NSURL URLWithString:text];
            if (url)
                [[UIApplication sharedApplication] openURL:url];
        }
    }
    int accuracy = 0;
    int wanted = yozora_core_geolocation_wanted(_core, &accuracy);
    if (wanted && !_location)
        _location = [[YZLocation alloc] init];
    [_location updateForCore:_core wanted:wanted != 0 highAccuracy:accuracy != 0];
    yozora_notification_request notification;
    while (yozora_core_take_notification_request(_core, &notification))
        yozora_core_notification_answer(_core, notification.id, 0);
    if (_alert || _sheet || _control || _picker || [self root].presentedViewController)
        return;
    yozora_dialog dialog;
    if (yozora_core_take_dialog(_core, &dialog)) {
        _alertID = dialog.id;
        _alertKind = YZAlertScript;
        BOOL alone = dialog.kind == YOZORA_DIALOG_ALERT;
        _alert = [[UIAlertView alloc] initWithTitle:[NSString stringWithUTF8String:dialog.host] message:[NSString stringWithUTF8String:dialog.message] delegate:self
                                  cancelButtonTitle:YZSafariText(alone ? @"OK" : @"Cancel") otherButtonTitles:alone ? nil : YZSafariText(@"OK"), nil];
        if (dialog.kind == YOZORA_DIALOG_PROMPT) {
            _alert.alertViewStyle = UIAlertViewStylePlainTextInput;
            [_alert textFieldAtIndex:0].text = [NSString stringWithUTF8String:dialog.value];
        }
        [_alert show];
        return;
    }
    yozora_auth_request auth;
    if (yozora_core_take_auth(_core, &auth)) {
        _alertID = auth.id;
        NSString *message = auth.realm[0] ? [NSString stringWithUTF8String:auth.realm] : nil;
        [self askKind:YZAlertAuth title:[NSString stringWithUTF8String:auth.host] message:message confirm:YZSafariText(@"Log In")];
        return;
    }
    yozora_geolocation_request place;
    if (yozora_core_take_geolocation_request(_core, &place)) {
        _alertID = place.id;
        [self askKind:YZAlertPlace title:[NSString stringWithUTF8String:place.origin] message:YZSafariText(@"May this website use your current location?")
              confirm:YZSafariText(@"Allow")];
        return;
    }
    yozora_hit hit;
    if (yozora_core_take_hit(_core, &hit)) {
        [self offerHit:&hit];
        return;
    }
    yozora_core *popup = yozora_core_take_popup(_core);
    if (popup) {
        [self openPopup:popup];
        return;
    }
    [self watchControls];
}

- (void)openPopup:(yozora_core *)popup {
    id browser = [self browser], from = [self document];
    id document = [[[NSClassFromString(@"TabDocument") alloc] initWithBrowserController:browser] autorelease];
    [[browser tabController] insertNewTabDocument:document openedFromTabDocument:from inBackground:NO animated:YES];
    YZSafariPage *page = [YZSafariPage takeOverView:[document webView]];
    if (!page || page->_core) {
        yozora_core_destroy_async(popup);
        return;
    }
    [document setBlankDocument:NO];
    [document setWasOpenedFromLink:YES];
    page->_popup = YES;
    page->_openedFrom = from;
    const char *address = yozora_core_url(popup);
    NSURL *url = address && *address ? [NSURL URLWithString:[NSString stringWithUTF8String:address]] : nil;
    [page takeCore:popup];
    [page tellLoading:url];
}

- (void)offerHit:(const yozora_hit *)hit {
    [_sheetLink release];
    [_sheetImage release];
    _sheetLink = hit->link[0] ? [[NSString alloc] initWithUTF8String:hit->link] : nil;
    _sheetImage = hit->image[0] ? [[NSString alloc] initWithUTF8String:hit->image] : nil;
    if (!_sheetLink && !_sheetImage)
        return;
    _sheet = [[UIActionSheet alloc] initWithTitle:_sheetLink ? _sheetLink : _sheetImage delegate:self cancelButtonTitle:nil destructiveButtonTitle:nil otherButtonTitles:nil];
    if (_sheetLink) {
        [_sheet addButtonWithTitle:YZSafariText(@"Open")];
        [_sheet addButtonWithTitle:YZSafariText(@"Open in New Page")];
    }
    if (_sheetImage)
        [_sheet addButtonWithTitle:YZSafariText(@"Save Image")];
    [_sheet addButtonWithTitle:YZSafariText(@"Copy")];
    _sheet.cancelButtonIndex = [_sheet addButtonWithTitle:YZSafariText(@"Cancel")];
    [_sheet showInView:[self host_view]];
}

- (void)actionSheet:(UIActionSheet *)sheet didDismissWithButtonIndex:(NSInteger)index {
    if (sheet != _sheet)
        return;
    NSString *pressed = index >= 0 && index != sheet.cancelButtonIndex ? [sheet buttonTitleAtIndex:index] : nil;
    [_sheet autorelease];
    _sheet = nil;
    NSURL *link = _sheetLink ? [NSURL URLWithString:_sheetLink] : nil;
    if (!pressed)
        return;
    if ([pressed isEqualToString:YZSafariText(@"Open")])
        [[self document] loadURL:link userDriven:YES];
    else if ([pressed isEqualToString:YZSafariText(@"Open in New Page")]) {
        [[self browser] loadURLInNewTab:link title:nil UUID:nil inBackground:NO animated:YES fromExternalApplication:NO restoringCloudTab:NO];
    } else if ([pressed isEqualToString:YZSafariText(@"Copy")]) {
        if (link)
            [UIPasteboard generalPasteboard].URL = link;
        else
            [UIPasteboard generalPasteboard].string = _sheetImage;
    } else if ([pressed isEqualToString:YZSafariText(@"Save Image")] && _core) {
        if (!_photos)
            _photos = [[NSMutableSet alloc] init];
        [_photos addObject:_sheetImage];
        yozora_core_download(_core, [_sheetImage UTF8String]);
    }
}

// a file the page handed over: a picture goes to the photos when that was asked for, others are shown by the viewer of the system, which has
// the button for the apps that open them too. the bar of Safari shows how far it is
- (void)watchDownloads {
    yozora_download list[8];
    int count = _shown ? yozora_downloads_list(list, 8) : 0;
    BOOL running = NO;
    for (int i = 0; i < count; ++i) {
        if (list[i].state == YOZORA_DOWNLOAD_RUNNING && !running) {
            running = YES;
        }
        if (list[i].state == YOZORA_DOWNLOAD_FAILED) {
            yozora_download_forget(list[i].id);
            [self tell:YZTCore([NSString stringWithUTF8String:list[i].error])];
        }
        if (list[i].state == YOZORA_DOWNLOAD_DONE && !_opener && ![self root].presentedViewController) {
            yozora_download_forget(list[i].id);
            [self openFile:[NSString stringWithUTF8String:list[i].path]];
        }
    }
    _fetching = running;
}

- (void)openFile:(NSString *)path {
    UIImage *image = [_photos count] ? [UIImage imageWithContentsOfFile:path] : nil;
    if (image) {
        [_photos removeObject:[_photos anyObject]];
        UIImageWriteToSavedPhotosAlbum(image, nil, NULL, NULL);
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
        return;
    }
    _opener = [[UIDocumentInteractionController interactionControllerWithURL:[NSURL fileURLWithPath:path]] retain];
    _opener.delegate = self;
    if ([_opener presentPreviewAnimated:YES] || [_opener presentOptionsMenuFromRect:CGRectZero inView:[self host_view] animated:YES])
        return;
    [_opener autorelease];
    _opener = nil;
    [self askKind:YZAlertFailure title:[path lastPathComponent] message:YZSafariText(@"No app on this iPhone opens this file.") confirm:nil];
}

- (UIViewController *)documentInteractionControllerViewControllerForPreview:(UIDocumentInteractionController *)controller {
    (void)controller;
    return [self root];
}
- (void)documentInteractionControllerDidEndPreview:(UIDocumentInteractionController *)controller {
    if (controller == _opener) {
        [_opener autorelease];
        _opener = nil;
    }
}
- (void)documentInteractionControllerDidDismissOptionsMenu:(UIDocumentInteractionController *)controller {
    [self documentInteractionControllerDidEndPreview:controller];
}

- (void)watchControls {
    yozora_core *core = _core;
    UIView *host = [self host_view];
    static yozora_choice *choice;
    if (!choice)
        choice = (yozora_choice *)malloc(sizeof(yozora_choice));
    if (choice && yozora_core_take_choice(core, choice)) {
        NSMutableArray *texts = [NSMutableArray array], *flags = [NSMutableArray array];
        for (int i = 0; i < choice->count; ++i) {
            NSString *text = [NSString stringWithUTF8String:choice->items[i].text];
            [texts addObject:text ? text : @""];
            [flags addObject:[NSNumber numberWithInt:choice->items[i].flags]];
        }
        unsigned identifier = choice->id;
        if (choice->multiple)
            _control = [[YZPickers presentMultipleChoicesInView:host title:nil texts:texts flags:flags bottomInset:0 completion:^(NSIndexSet *chosen) {
                [_control release];
                _control = nil;
                int indexes[YOZORA_CHOICE_MAX];
                int count = chosen ? 0 : -1;
                for (NSUInteger index = [chosen firstIndex]; index != NSNotFound && count < YOZORA_CHOICE_MAX; index = [chosen indexGreaterThanIndex:index])
                    indexes[count++] = (int)index;
                yozora_core_choices_respond(core, identifier, indexes, count);
            }] retain];
        else
            _control = [[YZPickers presentChoicesInView:host title:nil texts:texts flags:flags selected:choice->selected bottomInset:0 completion:^(NSInteger index) {
                [_control release];
                _control = nil;
                yozora_core_choice_respond(core, identifier, (int)index);
            }] retain];
        return;
    }
    yozora_file_request file;
    if (yozora_core_take_files(core, &file)) {
        unsigned identifier = file.id;
        __block YZFilePicker *picker = nil;
        picker = [[YZFilePicker alloc] initWithHost:[self root] accept:[NSString stringWithUTF8String:file.accept] multiple:file.multiple != 0 bottomInset:0
                                         completion:^(NSArray *paths) {
            if (_picker != picker)
                return;
            YZFilePicker *done = _picker;
            _picker = nil;
            const char *list[64];
            int count = 0;
            for (NSString *path in paths) {
                if (count < 64)
                    list[count++] = [path fileSystemRepresentation];
            }
            yozora_core_files_respond(core, identifier, list, count);
            [done release];
        }];
        _picker = picker;
        [picker present];
        return;
    }
    yozora_color_request color;
    if (yozora_core_take_color(core, &color)) {
        unsigned identifier = color.id;
        _control = [[YZPickers presentColorInView:host value:[NSString stringWithUTF8String:color.value] bottomInset:0 completion:^(NSString *hex) {
            [_control release];
            _control = nil;
            yozora_core_color_respond(core, identifier, [hex UTF8String]);
        }] retain];
        return;
    }
    yozora_date_request date;
    if (yozora_core_take_date(core, &date)) {
        unsigned identifier = date.id;
        _control = [[YZPickers presentDateInView:host type:[NSString stringWithUTF8String:date.type] value:[NSString stringWithUTF8String:date.value]
                                         minimum:date.minimum maximum:date.maximum step:date.step bottomInset:0 completion:^(NSString *value) {
            [_control release];
            _control = nil;
            yozora_core_date_respond(core, identifier, [value UTF8String]);
        }] retain];
    }
}

#pragma mark video and audio

- (void)handleMedia:(const yozora_media_request *)request {
    if (!_players)
        _players = [[NSMutableDictionary alloc] init];
    NSNumber *key = [NSNumber numberWithUnsignedInt:request->id];
    YZMediaPlayer *player = [_players objectForKey:key];
    if (request->command == YOZORA_MEDIA_OPEN) {
        [player shutDown];
        player = [[[YZMediaPlayer alloc] initWithRequest:request core:_core] autorelease];
        [_players setObject:player forKey:key];
        if (request->replaces && _video.mediaID == request->replaces && player.videoLayer)
            [_video takePlayer:player];
        return;
    }
    [player handleRequest:request];
    if (request->command == YOZORA_MEDIA_FULLSCREEN) {
        if (request->value > 0) {
            UIViewController *root = [self root];
            if (!player || !player.videoLayer || _video || !_shown || root.presentedViewController) {
                yozora_core_media_event(_core, request->id, YOZORA_MEDIA_FULLSCREEN_LEFT, 0, 0);
                return;
            }
            _video = [[YZVideoController alloc] initWithPlayer:player title:player.title];
            _video.delegate = self;
            [root presentViewController:_video animated:YES completion:nil];
        } else if (_video.mediaID == request->id)
            [self dismissVideoAnimated:YES];
    }
    if (request->command == YOZORA_MEDIA_CLOSE) {
        if (_video && _video.mediaID == request->id)
            [self dismissVideoAnimated:YES];
        [_players removeObjectForKey:key];
    }
}

- (void)dismissVideoAnimated:(BOOL)animated {
    if (!_video)
        return;
    YZVideoController *controller = _video;
    _video = nil;
    controller.delegate = nil;
    [controller shutDown];
    unsigned mediaID = controller.mediaID;
    _leavingVideo = mediaID;
    [[self root] dismissViewControllerAnimated:animated completion:^{
        if (_leavingVideo == mediaID)
            _leavingVideo = 0;
        [controller release];
    }];
}

- (void)videoControllerFinished:(YZVideoController *)controller failed:(BOOL)failed {
    (void)failed;
    if (controller != _video)
        return;
    unsigned mediaID = controller.mediaID;
    [self dismissVideoAnimated:YES];
    if (_core)
        yozora_core_media_event(_core, mediaID, YOZORA_MEDIA_FULLSCREEN_LEFT, 0, 0);
}

#pragma mark find on page

- (void)countMatches:(NSString *)text {
    if (!_core)
        return;
    [_findText release];
    _findText = [text copy];
    if (![text length]) {
        [self endFind];
        [[_web _findDelegate] _webView:_web didCountMatches:0 forString:text];
        return;
    }
    _finding = YES;
    _findAsked = 1;
    yozora_core_find_count(_core, [text UTF8String]);
}

- (void)find:(NSString *)text backwards:(BOOL)backwards {
    if (!_core)
        return;
    if (![text length]) {
        [self countMatches:text];
        return;
    }
    [text retain];
    [_findText release];
    _findText = text;
    _finding = YES;
    _findAsked = 2;
    // a text that was only counted so far starts at its first place
    yozora_core_find_step(_core, [text UTF8String], backwards ? -1 : 1);
}

- (void)endFind {
    if (!_core || !_finding)
        return;
    _finding = NO;
    _findAsked = 0;
    yozora_core_find_clear(_core);
}

// the core has the number a moment later
- (void)updateFind {
    if (!_finding || !_findAsked || !_shown || yozora_core_find_pending(_core))
        return;
    yozora_find_state state;
    yozora_core_find_state(_core, &state);
    int asked = _findAsked;
    _findAsked = 0;
    id delegate = [_web _findDelegate];
    if (asked == 1)
        [delegate _webView:_web didCountMatches:state.count forString:_findText];
    else if (state.count)
        [delegate _webView:_web didFindMatches:state.count forString:_findText withMatchIndex:state.index - 1];
    else
        [delegate _webView:_web didFailToFindString:_findText];
}

#pragma mark the page view

- (void)pageView:(YZPageView *)view tappedAtPoint:(CGPoint)point {
    (void)view;
    if (_core)
        yozora_core_tap(_core, (int)point.x, (int)point.y);
}
- (void)pageViewTouched:(YZPageView *)view {
    (void)view;
    YZLink.frameInterval = 1;
}

- (void)pageViewDidScroll:(YZPageView *)view { (void)view; }
- (void)pageViewDidChangeRasterFactor:(YZPageView *)view {
    (void)view;
    [self layout];
}
- (int)pageView:(YZPageView *)view moveBarsBy:(int)distance {
    (void)view;
    if (!_shown)
        return 0;
    id animator = YZIvar([self browser], "_dynamicBarAnimator");
    CGFloat before = [animator topBarHeight];
    if (!_draggingBars) {
        _draggingBars = YES;
        _barsOffset = 0;
        [animator beginDraggingWithOffset:0];
    }
    _barsOffset += distance;
    [animator updateDraggingWithOffset:_barsOffset];
    return (int)lround(before - [animator topBarHeight]);
}

// the bars come to rest when the finger let go, and come back when the page is thrown towards its top
- (void)settleBars {
    int row = yozora_core_scroll_y(_core);
    if (_draggingBars && !_view.active) {
        _draggingBars = NO;
        [YZIvar([self browser], "_dynamicBarAnimator") endDraggingWithTargetOffset:_barsOffset velocity:0];
    }
    if (_view.flinging && row < _flingRow - 16) {
        id browser = [self browser];
        if (![YZIvar(browser, "_dynamicBarAnimator") state])
            [browser showBars];
    }
    _flingRow = row;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (![gesture isKindOfClass:[UIScreenEdgePanGestureRecognizer class]])
        return YES;
    return [self canGo:[(UIScreenEdgePanGestureRecognizer *)gesture edges] == UIRectEdgeLeft ? -1 : 1];
}

// the way back from the edge: the page follows the finger, and goes when it was moved far enough
- (void)edgePan:(UIScreenEdgePanGestureRecognizer *)gesture {
    int way = gesture.edges == UIRectEdgeLeft ? -1 : 1;
    CGFloat moved = [gesture translationInView:_web].x * -way, speed = [gesture velocityInView:_web].x * -way;
    moved = MAX((CGFloat)0, moved);
    if (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged) {
        _view.transform = CGAffineTransformMakeTranslation(moved * -way, 0);
        return;
    }
    BOOL goes = gesture.state == UIGestureRecognizerStateEnded && (moved > _web.bounds.size.width / 2 || (moved > 30 && speed > 300));
    [UIView animateWithDuration:0.2 animations:^{
        _view.transform = goes ? CGAffineTransformMakeTranslation(_web.bounds.size.width * -way, 0) : CGAffineTransformIdentity;
    } completion:^(BOOL finished) {
        (void)finished;
        _view.transform = CGAffineTransformIdentity;
        if (goes) {
            [_view clearFrame];
            [self go:way];
        }
    }];
}

- (void)pageView:(YZPageView *)view shareText:(NSString *)text fromRect:(CGRect)rect {
    (void)view;
    (void)rect;
    UIActivityViewController *share = [[[UIActivityViewController alloc] initWithActivityItems:[NSArray arrayWithObject:text] applicationActivities:nil] autorelease];
    [[self root] presentViewController:share animated:YES completion:nil];
}@end
