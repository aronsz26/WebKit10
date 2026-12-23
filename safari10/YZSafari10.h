#import <UIKit/UIKit.h>
#import "../app/YZPageView.h"

// Safari of ios 10. it keeps its own web view, and that view answers from a page of the new engine as long as it has one
#define YZSafariResources @"/private/var/lib/webkit10"
#define YZSafariData @"/private/var/lib/webkit10/data"
#define YZSafariSettingsPath @"/private/var/mobile/Library/Preferences/com.aronsz26.webkit10.safari.plist"

void YZSafariReloadSettings(void);

// the calls of Safari and of the WebKit under it that are used here, their classes are not linked
@interface NSObject (YZSafariCalls)
+ (id)tabDocumentForWKWebView:(id)view;
+ (id)sharedHistory;
- (void)goToURL:(NSURL *)url;
- (NSArray *)browserControllers;
- (id)tabController;
- (id)activeTabDocument;
- (NSArray *)currentTabDocuments;
- (void)setActiveTabDocument:(id)document animated:(BOOL)animated;
- (void)closeTabDocument:(id)document animated:(BOOL)animated;
- (void)insertNewTabDocument:(id)document openedFromTabDocument:(id)from inBackground:(BOOL)background animated:(BOOL)animated;
- (id)initWithBrowserController:(id)browser;
- (id)loadURLInNewTab:(NSURL *)url title:(NSString *)title UUID:(id)identifier inBackground:(BOOL)background animated:(BOOL)animated fromExternalApplication:(BOOL)external restoringCloudTab:(BOOL)cloud;
- (id)loadURL:(NSURL *)url userDriven:(BOOL)userDriven;
- (void)setBlankDocument:(BOOL)blank;
- (void)setWasOpenedFromLink:(BOOL)link;
- (void)setSuppressingProgressAnimationForNavigationGesture:(BOOL)suppress;
- (void)setNeedsNewTabSnapshot;
- (id)webView;
- (BOOL)isPrivateBrowsingEnabled;
- (BOOL)isShowingFavorites;
- (id)rootViewController;
- (CGFloat)_navigationBarSquishedHeight;
- (CGFloat)_navigationBarDesiredHeight;
- (CGFloat)buttonBarHeight;
- (void)updateDynamicBarGeometry;
- (void)showBars;
- (CGFloat)topBarHeight;
- (long long)state;
- (void)beginDraggingWithOffset:(CGFloat)offset;
- (void)updateDraggingWithOffset:(CGFloat)offset;
- (void)endDraggingWithTargetOffset:(CGFloat)offset velocity:(CGFloat)velocity;
- (void)setMinimumTopBarHeight:(CGFloat)height;
- (void)setMaximumBottomBarOffset:(CGFloat)offset;
- (id)configuration;
- (id)preferences;
- (BOOL)javaScriptEnabled;
- (void)setPlaceholderImage:(UIImage *)image;
- (id)initWithData:(NSData *)data;
- (NSData *)data;
- (id)navigationDelegate;
- (void)webView:(id)view didStartProvisionalNavigation:(id)navigation;
- (void)webView:(id)view didCommitNavigation:(id)navigation;
- (void)webView:(id)view didFinishNavigation:(id)navigation;
- (void)webView:(id)view didFailProvisionalNavigation:(id)navigation withError:(NSError *)error;
- (void)_webView:(id)view didNavigateWithNavigationData:(id)data;
- (void)_webView:(id)view didUpdateHistoryTitle:(NSString *)title forURL:(NSURL *)url;
- (id)_findDelegate;
- (void)_webView:(id)view didCountMatches:(NSUInteger)matches forString:(NSString *)string;
- (void)_webView:(id)view didFindMatches:(NSUInteger)matches forString:(NSString *)string withMatchIndex:(NSInteger)index;
- (void)_webView:(id)view didFailToFindString:(NSString *)string;
@end

id YZIvar(id object, const char *name);
void YZSetFlag(id object, const char *name, BOOL value);
NSString *YZSafariText(NSString *english);
BOOL YZSafariHandlesURL(NSURL *url);

// a place in the list of a tab, with what Safari asks of the items of its web view
@interface YZSafariItem : NSObject {
    NSURL *_url;
    NSString *_title;
    int _row;
    int _bookmark;
    id _sharedLink;
    id _document;
    BOOL _bars;
}
@property(nonatomic, retain) NSURL *URL;
@property(nonatomic, copy) NSString *title;
/* how far down the page stood when it was left */
@property(nonatomic, assign) int row;
+ (YZSafariItem *)itemWithURL:(NSURL *)url title:(NSString *)title;
@end

@interface YZSafariList : NSObject {
    NSArray *_items;
    NSInteger _current;
}
- (id)initWithItems:(NSArray *)items current:(NSInteger)current;
@end

// one page of the new engine over the web view of a tab
@interface YZSafariPage : NSObject
+ (YZSafariPage *)pageOfView:(id)view;
/* makes the page of a web view when there is none yet */
+ (YZSafariPage *)takeOverView:(id)view;
/* the web view answers for itself again, or closes */
+ (void)leaveView:(id)view;
/* the page of the tab in front, when it is the one on the screen */
+ (YZSafariPage *)shownPageOfBrowser:(id)browser;
+ (NSArray *)pages;
+ (void)releaseMemory;
+ (void)enterBackground;
+ (void)leaveBackground;
+ (void)settingsChanged;
@property(nonatomic, readonly) NSURL *URL;
@property(nonatomic, readonly) NSURL *committedURL;
@property(nonatomic, readonly) NSString *title;
@property(nonatomic, readonly) double progress;
@property(nonatomic, readonly) BOOL loading;
@property(nonatomic, readonly) BOOL secure;
@property(nonatomic, readonly) BOOL shown;
- (YZSafariList *)list;
- (BOOL)canGo:(int)offset;
- (void)go:(int)offset;
- (void)goToItem:(id)item;
- (void)loadURL:(NSURL *)url;
- (void)reload;
- (void)stop;
- (void)scrollToTop;
/* the desktop version of the site in the tab, until an address of another site is opened */
- (void)requestDesktopSite;
- (BOOL)desktop;
- (void)runScript:(NSString *)source completion:(void (^)(id, NSError *))completion;
- (void)setInsets:(UIEdgeInsets)insets;
/* the top of the web view with the page in it, as many pixels wide as asked for */
- (UIImage *)pictureOfRect:(CGRect)rect width:(CGFloat)pixels;
/* what Safari keeps of a tab, readable for the engine of the system as well */
- (NSData *)stateData;
- (BOOL)restoreStateData:(NSData *)data navigate:(BOOL)navigate;
- (void)countMatches:(NSString *)text;
- (void)find:(NSString *)text backwards:(BOOL)backwards;
- (void)endFind;
- (NSString *)host;
- (id)document;
/* the value of a script in the world of the tools */
- (void)evaluate:(NSString *)source completion:(void (^)(NSString *))completion;
/* the article of the page as a page of its own, nil when it has none */
- (void)readArticle:(void (^)(NSString *))completion;
- (BOOL)offersLargeScripts;
- (void)toggleLargeScripts;
@end

void YZSafariReaderStart(void);
void YZSafariReaderLookAt(YZSafariPage *page);
BOOL YZSafariReaderKeeps(NSURL *url);

NSArray *YZSafariStateItems(NSData *data, NSInteger *current);
