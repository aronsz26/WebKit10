// what the files of the app find in place of the bundle and the settings of an app
#import "YZSafari10.h"
#import "../app/YZSettings.h"
#undef mainBundle
#undef standardUserDefaults

@interface YZSafariDefaults : NSObject {
    NSMutableDictionary *_values;
}
- (void)reload;
@end

@implementation YZSafariDefaults
- (id)init {
    self = [super init];
    if (self)
        [self reload];
    return self;
}
- (void)dealloc {
    [_values release];
    [super dealloc];
}
- (void)reload {
    @synchronized(self) {
        [_values release];
        _values = [[NSMutableDictionary alloc] initWithContentsOfFile:YZSafariSettingsPath];
        if (!_values)
            _values = [[NSMutableDictionary alloc] init];
        // the lists and pickers of the pages look like the rest of the system
        if (![_values objectForKey:@"YZDesign"])
            [_values setObject:[NSNumber numberWithInt:YZDesignClassic] forKey:@"YZDesign"];
        // and carry the blue of the system
        if (![_values objectForKey:@"YZAccentHue"])
            [_values addEntriesFromDictionary:[NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithFloat:214], @"YZAccentHue",
                                               [NSNumber numberWithFloat:0.76f], @"YZAccentSaturation", [NSNumber numberWithFloat:0.87f], @"YZAccentBrightness", nil]];
    }
}
- (id)objectForKey:(NSString *)key {
    @synchronized(self) {
        return [[[_values objectForKey:key] retain] autorelease];
    }
}
- (void)setObject:(id)value forKey:(NSString *)key {
    @synchronized(self) {
        if (value)
            [_values setObject:value forKey:key];
        else
            [_values removeObjectForKey:key];
    }
}
- (void)removeObjectForKey:(NSString *)key { [self setObject:nil forKey:key]; }
- (id)objectForKey:(NSString *)key ofClass:(Class)type {
    id value = [self objectForKey:key];
    return [value isKindOfClass:type] ? value : nil;
}
- (NSString *)stringForKey:(NSString *)key { return [self objectForKey:key ofClass:[NSString class]]; }
- (NSArray *)arrayForKey:(NSString *)key { return [self objectForKey:key ofClass:[NSArray class]]; }
- (NSDictionary *)dictionaryForKey:(NSString *)key { return [self objectForKey:key ofClass:[NSDictionary class]]; }
- (BOOL)boolForKey:(NSString *)key { return [[self objectForKey:key ofClass:[NSNumber class]] boolValue]; }
- (NSInteger)integerForKey:(NSString *)key { return [[self objectForKey:key ofClass:[NSNumber class]] integerValue]; }
- (float)floatForKey:(NSString *)key { return [[self objectForKey:key ofClass:[NSNumber class]] floatValue]; }
- (double)doubleForKey:(NSString *)key { return [[self objectForKey:key ofClass:[NSNumber class]] doubleValue]; }
- (void)setBool:(BOOL)value forKey:(NSString *)key { [self setObject:[NSNumber numberWithBool:value] forKey:key]; }
- (void)setInteger:(NSInteger)value forKey:(NSString *)key { [self setObject:[NSNumber numberWithInteger:value] forKey:key]; }
- (void)setFloat:(float)value forKey:(NSString *)key { [self setObject:[NSNumber numberWithFloat:value] forKey:key]; }
- (void)setDouble:(double)value forKey:(NSString *)key { [self setObject:[NSNumber numberWithDouble:value] forKey:key]; }
- (BOOL)synchronize {
    @synchronized(self) {
        return [_values writeToFile:YZSafariSettingsPath atomically:YES];
    }
}
@end

NSString *YZSafariHome(void) { return YZSafariData; }

static YZSafariDefaults *YZSharedDefaults(void) {
    static YZSafariDefaults *defaults;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ defaults = [[YZSafariDefaults alloc] init]; });
    return defaults;
}

void YZSafariReloadSettings(void) { [YZSharedDefaults() reload]; }

@implementation NSUserDefaults (YZSafari)
+ (NSUserDefaults *)yz_standardUserDefaults { return (NSUserDefaults *)YZSharedDefaults(); }
@end

@implementation NSBundle (YZSafari)
+ (NSBundle *)yz_mainBundle {
    static NSBundle *bundle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ bundle = [[NSBundle bundleWithPath:YZSafariResources] retain]; });
    return bundle;
}
@end
