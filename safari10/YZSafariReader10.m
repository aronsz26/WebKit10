// the reader view of Safari for the pages of the new engine. Safari asks a helper in the process of its own engine whether a page holds an article,
// and has it fill a second web view. this answers in place of that helper: our page finds the article, and the second web view, which stays one of the
// system, shows it. so the button, the change over, the choice of letters and colours are those of Safari
#import "YZSafari10.h"
#import <objc/runtime.h>
#import <WebKit/WebKit.h>

@interface NSObject (YZSafariReaderCalls)
- (id)readerContext;
- (id)readerWebView;
- (NSURL *)readerURL;
- (void)didDetermineReaderAvailability:(BOOL)available;
- (void)didSetReaderConfiguration:(NSDictionary *)configuration;
- (void)didPrepareReaderContentForDisplay:(NSString *)language;
- (void)didCollectReaderContentForMail:(id)content;
- (void)didPrepareReaderContentForPrinting:(id)frame;
- (NSString *)familyName;
@end

static char YZReaderKey;
static id (*YZSystemProxy)(id, SEL);

// as Firefox judges it (Readability-readerable, Apache 2.0): enough long paragraphs outside of lists and side matter. the start page of a site is none
static NSString *const YZReaderCheck =
    @"(function(){if(location.pathname=='/'||!/^https?:/.test(location.protocol))return 'no';"
     "var n=document.querySelectorAll('p,pre,article'),score=0,no=/-ad-|banner|combx|comment|community|cover-wrap|disqus|extra|footer|gdpr|header|legends|menu|related|remark|replies|rss|shoutbox|sidebar|skyscraper|social|sponsor|supplemental|ad-break|agegate|pagination|pager|popup|yom-remote|consent|cookie/i,yes=/and|article|body|column|content|main|shadow/i;"
     "for(var i=0;i<n.length;i++){var e=n[i],m=e.className+' '+e.id;if(no.test(m)&&!yes.test(m))continue;if(e.closest('li p,[role=dialog],[aria-modal=true]')&&e.tagName=='P')continue;"
     "var l=(e.textContent||'').trim().length;if(l<140||!e.getClientRects().length)continue;score+=Math.sqrt(l-140);if(score>20)return 'yes'}return 'no'})()";

static NSArray *YZReaderThemes(void) {
    return [NSArray arrayWithObjects:@"White", @"Sepia", @"Gray", @"Night", nil];
}

@interface YZSafariReader : NSObject {
    id _context;   // owns this
    NSString *_html;
}
@end

@implementation YZSafariReader

+ (YZSafariReader *)readerOfContext:(id)context {
    YZSafariReader *reader = objc_getAssociatedObject(context, &YZReaderKey);
    if (!reader) {
        reader = [[[YZSafariReader alloc] init] autorelease];
        reader->_context = context;
        objc_setAssociatedObject(context, &YZReaderKey, reader, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return reader;
}

- (void)dealloc {
    [_html release];
    [super dealloc];
}

// what is not answered here goes to the helper of the system as before
- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    NSMethodSignature *signature = [super methodSignatureForSelector:selector];
    return signature ? signature : [YZSystemProxy(_context, @selector(readerControllerProxy)) methodSignatureForSelector:selector];
}
- (void)forwardInvocation:(NSInvocation *)invocation { [invocation invokeWithTarget:YZSystemProxy(_context, @selector(readerControllerProxy))]; }

- (id)document { return YZIvar(_context, "_tabDocument"); }
- (WKWebView *)web { return [[self document] readerWebView]; }

#pragma mark letters and colours

- (NSMutableDictionary *)settings {
    NSDictionary *kept = [_context configuration];
    return kept ? [[kept mutableCopy] autorelease] : [NSMutableDictionary dictionary];
}
// that of the article, or that of the device when the page names none
- (NSString *)language {
    NSString *language = nil;
    NSRange from = [_html rangeOfString:@" lang=\"" options:0 range:NSMakeRange(0, MIN((NSUInteger)200, [_html length]))];
    if (from.length) {
        NSRange rest = NSMakeRange(NSMaxRange(from), MIN((NSUInteger)20, [_html length] - NSMaxRange(from)));
        NSRange to = [_html rangeOfString:@"\"" options:0 range:rest];
        if (to.length)
            language = [_html substringWithRange:NSMakeRange(rest.location, to.location - rest.location)];
    }
    if (![language length])
        language = [[NSLocale preferredLanguages] count] ? [[NSLocale preferredLanguages] objectAtIndex:0] : @"en";
    // only chinese has letters of its own for each way of writing it
    if ([[language lowercaseString] hasPrefix:@"zh"])
        return [language rangeOfString:@"TW" options:NSCaseInsensitiveSearch].length || [language rangeOfString:@"Hant" options:NSCaseInsensitiveSearch].length ? @"zh-Hant" : @"zh-Hans";
    return [[[language componentsSeparatedByString:@"-"] objectAtIndex:0] lowercaseString];
}
- (int)sizeIndex:(NSDictionary *)settings {
    id sizes = [settings objectForKey:@"fontSizeIndexForSizeClass"];
    id index = [sizes isKindOfClass:[NSDictionary class]] ? [[sizes allValues] lastObject] : nil;
    return [index respondsToSelector:@selector(intValue)] ? MAX(0, MIN(11, [index intValue])) : 3;
}
- (NSString *)style {
    // sizes and colours are those of the reader of the system
    static const int sizes[] = { 15, 16, 17, 18, 19, 20, 21, 23, 26, 28, 37, 46 }, lines[] = { 25, 26, 27, 28, 29, 30, 32, 34, 38, 40, 51, 62 };
    static NSString *const colours[][4] = { { @"#fbfbfb", @"#1b1b1b", @"#416ed2", @"#dcdcdc" }, { @"#f8f1e3", @"#4f321c", @"#d19600", @"#e6dac9" },
        { @"#5a5a5c", @"rgba(255,255,255,.7)", @"rgba(84,190,255,.95)", @"#6f6f6f" }, { @"#121212", @"#b0b0b0", @"rgba(84,190,255,.95)", @"#3e3e3e" } };
    NSDictionary *settings = [self settings];
    NSUInteger theme = [YZReaderThemes() indexOfObject:[settings objectForKey:@"themeName"] ? [settings objectForKey:@"themeName"] : @"White"];
    if (theme == NSNotFound)
        theme = 0;
    id families = [settings objectForKey:@"fontFamilyNameForLanguageTag"];
    id family = [families isKindOfClass:[NSDictionary class]] ? [families objectForKey:[self language]] : nil;
    if (![family isKindOfClass:[NSString class]] || ![family length] || [family hasPrefix:@"."] || [family isEqualToString:@"System"])
        family = @"-apple-system";
    else
        family = [NSString stringWithFormat:@"\"%@\"", [family stringByReplacingOccurrencesOfString:@"\"" withString:@""]];
    NSString *const *c = colours[theme];
    int index = [self sizeIndex:settings];
    return [NSString stringWithFormat:@"html{-webkit-text-size-adjust:none;background:%@}"
        "body{margin:0;background:%@;color:%@;font:%dpx/%dpx %@,-apple-system,Georgia;word-wrap:break-word}"
        "article{max-width:42em;margin:0 auto;padding:24px 20px 64px}.meta{opacity:.65;font-size:.82em;margin:0 0 .6em}h1{font-size:1.25em;line-height:1.4}.meta+h1{font-size:1.68em;font-weight:400;line-height:1.2;margin:0 0 .5em}"
        "h2,h3,h4{line-height:1.3;margin:1.4em 0 .5em}h2{font-size:1.125em}h3,h4{font-size:1em}p,ul,ol,blockquote,figure,pre,table{margin:0 0 1em}ul,ol{padding-left:1.3em}a{color:%@;text-decoration:none}"
        "img,video,svg,iframe{max-width:100%%;height:auto}figure{margin-left:0;margin-right:0}figcaption{opacity:.7;font-size:.82em}"
        "blockquote{margin-left:0;padding-left:1em;border-left:3px solid %@}pre,code{font-family:Menlo,monospace;font-size:.85em}pre{overflow:auto}"
        "table{display:block;overflow:auto;border-collapse:collapse;font-size:.85em}td,th{border:1px solid %@;padding:.3em .5em}hr{border:0;border-top:1px solid %@}"
        ".source{margin-top:2em;padding-top:1em;border-top:1px solid %@;font-size:.82em}", c[0], c[0], c[1], sizes[index], lines[index], family, c[2], c[3], c[3], c[3], c[3]];
}
- (void)keep:(NSMutableDictionary *)settings {
    // the reader of the system takes only what has its version
    [settings setObject:[NSNumber numberWithInt:4] forKey:@"version"];
    [_context didSetReaderConfiguration:settings];
    NSString *style = [[[self style] stringByReplacingOccurrencesOfString:@"\\" withString:@""] stringByReplacingOccurrencesOfString:@"'" withString:@""];
    [[self web] evaluateJavaScript:[NSString stringWithFormat:@"document.querySelector('style').textContent='%@'", style] completionHandler:nil];
}
// the choice of letters marks only what was kept, so the reader of the system keeps what it starts with. this too
- (void)keepDefaults {
    NSMutableDictionary *settings = [self settings];
    id kept = [settings objectForKey:@"fontFamilyNameForLanguageTag"];
    if ([kept isKindOfClass:[NSDictionary class]] && [kept objectForKey:[self language]] && [settings objectForKey:@"themeName"])
        return;
    NSMutableDictionary *names = [kept isKindOfClass:[NSDictionary class]] ? [[kept mutableCopy] autorelease] : [NSMutableDictionary dictionary];
    if (![names objectForKey:[self language]])
        [names setObject:@"System" forKey:[self language]];
    [settings setObject:names forKey:@"fontFamilyNameForLanguageTag"];
    if (![settings objectForKey:@"themeName"])
        [settings setObject:@"White" forKey:@"themeName"];
    [settings setObject:[NSDictionary dictionaryWithObject:[NSNumber numberWithInt:[self sizeIndex:settings]] forKey:@"all"] forKey:@"fontSizeIndexForSizeClass"];
    [settings setObject:[NSNumber numberWithInt:4] forKey:@"version"];
    [_context didSetReaderConfiguration:settings];
}
- (void)setReaderTheme:(NSString *)name {
    if (![YZReaderThemes() containsObject:name])
        return;
    NSMutableDictionary *settings = [self settings];
    [settings setObject:name forKey:@"themeName"];
    [self keep:settings];
}
- (void)setReaderFont:(id)font {
    NSString *name = [font isKindOfClass:[NSString class]] ? font : [font respondsToSelector:@selector(familyName)] ? [font familyName] : nil;
    if (![name length])
        return;
    NSMutableDictionary *settings = [self settings];
    id kept = [settings objectForKey:@"fontFamilyNameForLanguageTag"];
    NSMutableDictionary *names = [kept isKindOfClass:[NSDictionary class]] ? [[kept mutableCopy] autorelease] : [NSMutableDictionary dictionary];
    [names setObject:name forKey:[self language]];
    [settings setObject:names forKey:@"fontFamilyNameForLanguageTag"];
    [self keep:settings];
}
- (void)changeSizeBy:(int)step {
    NSMutableDictionary *settings = [self settings];
    id kept = [settings objectForKey:@"fontSizeIndexForSizeClass"];
    NSNumber *index = [NSNumber numberWithInt:MAX(0, MIN(11, [self sizeIndex:settings] + step))];
    NSMutableDictionary *sizes = [NSMutableDictionary dictionary];
    for (id key in [kept isKindOfClass:[NSDictionary class]] && [kept count] ? [kept allKeys] : [NSArray arrayWithObject:@"all"])
        [sizes setObject:index forKey:key];
    [settings setObject:sizes forKey:@"fontSizeIndexForSizeClass"];
    [self keep:settings];
}
- (void)increaseReaderTextSize { [self changeSizeBy:1]; }
- (void)decreaseReaderTextSize { [self changeSizeBy:-1]; }

#pragma mark the article

// the block holds the context, and so this
static void YZReaderWait(YZSafariReader *reader, id context, NSString *html, int turn) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (reader->_html != html)
            return;
        WKWebView *web = [reader web];
        if (web && [web isLoading] && turn < 14)
            YZReaderWait(reader, context, html, turn + 1);
        else
            [context didPrepareReaderContentForDisplay:[reader language]];
    });
}
- (void)showHTML:(NSString *)html {
    // a page that gave its memory back has no article to tell, what is shown stays
    if (!html && _html) {
        YZReaderWait(self, _context, _html, 0);
        return;
    }
    // the style is made in the language of the article
    [_html release];
    _html = [html copy];
    [self keepDefaults];
    NSRange from = [html rangeOfString:@"<style>"], to = [html rangeOfString:@"</style>"];
    if (from.length && to.length && to.location > from.location) {
        NSUInteger start = NSMaxRange(from);
        html = [html stringByReplacingCharactersInRange:NSMakeRange(start, to.location - start) withString:[self style]];
    }
    if (!html)
        html = [NSString stringWithFormat:@"<!DOCTYPE html><meta name=viewport content=\"width=device-width\"><style>%@</style><article><p>%@</p></article>", [self style], YZSafariText(@"No Article Found")];
    // the scripts of the article have no place here
    NSRange head = [html rangeOfString:@"<style>"];
    html = [html stringByReplacingCharactersInRange:NSMakeRange(head.location, 0) withString:@"<meta http-equiv=\"Content-Security-Policy\" content=\"script-src 'none'\">"];
    [_html release];
    _html = [html copy];
    [[self web] loadHTMLString:_html baseURL:[_context readerURL]];
    YZReaderWait(self, _context, _html, 0);
}
- (void)loadArticle {
    YZSafariPage *page = [YZSafariPage pageOfView:[[self document] webView]];
    id context = [_context retain];
    [page readArticle:^(NSString *html) {
        if ([self web])
            [self showHTML:html];
        [context release];
    }];
}

#pragma mark what Safari tells the helper

- (void)prepareToTransitionToReader { }
- (void)didCreateReaderPageContextHandle:(id)handle { (void)handle; [self loadArticle]; }
- (void)loadNewReaderArticle { [self loadArticle]; }
- (void)setReaderInitialTopScrollOffset:(long long)offset configuration:(NSDictionary *)configuration isViewingArchive:(BOOL)archive { (void)offset; (void)configuration; (void)archive; }
- (void)setInitalArticleScrollPositionAsDictionary:(NSDictionary *)position { (void)position; }
- (void)collectReaderContentForMail { [_context didCollectReaderContentForMail:_html]; }
@end

#pragma mark is there an article

static void YZReaderTry(YZSafariPage *page, NSURL *url, int turn) {
    [page retain];
    [url retain];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((turn ? 2.5 : 0.8) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (page.loading || ![page.URL isEqual:url]) {
            [page release];
            [url release];
            return;
        }
        [page evaluate:YZReaderCheck completion:^(NSString *answer) {
            BOOL found = [answer rangeOfString:@"yes"].length > 0;
            if (!page.loading && [page.URL isEqual:url]) {
                if (found || turn)
                    [[[page document] readerContext] didDetermineReaderAvailability:found];
                else
                    YZReaderTry(page, url, 1);
            }
            [page release];
            [url release];
        }];
    });
}
void YZSafariReaderLookAt(YZSafariPage *page) {
    if (YZSystemProxy && page.URL)
        YZReaderTry(page, page.URL, 0);
}

static id YZReaderProxy(id self, SEL _cmd) {
    return [YZSafariPage pageOfView:[YZIvar(self, "_tabDocument") webView]] ? [YZSafariReader readerOfContext:self] : YZSystemProxy(self, _cmd);
}
/* the reader view of a page of ours is filled by us, its own address leads nowhere */
BOOL YZSafariReaderKeeps(NSURL *url) { return YZSystemProxy && [[url scheme] hasPrefix:@"safari-reader"]; }
void YZSafariReaderStart(void) {
    Method method = class_getInstanceMethod(NSClassFromString(@"ReaderContextWK2"), @selector(readerControllerProxy));
    if (!method) {
        NSLog(@"webkit10: no reader");
        return;
    }
    YZSystemProxy = (__typeof__(YZSystemProxy))method_getImplementation(method);
    method_setImplementation(method, (IMP)YZReaderProxy);
}
