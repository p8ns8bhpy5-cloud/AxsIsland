#import "AxsIslandConfig.h"
#import "AxsIslandPreferences.h"

@interface AxsIslandConfig ()
@property (atomic, copy) NSDictionary *snapshot;
@property (nonatomic, strong) dispatch_queue_t reloadQueue;
- (void)axs_island_reloadAndNotify:(BOOL)notify;
@end

static void axs_island_preferencesDidChange(CFNotificationCenterRef center, void *observer,
                                            CFStringRef name, const void *object, CFDictionaryRef info) {
    AxsIslandConfig *config = (__bridge AxsIslandConfig *)observer;
    dispatch_async(config.reloadQueue, ^{
        [config axs_island_reload];
    });
}

@implementation AxsIslandConfig

+ (instancetype)axs_island_shared {
    static AxsIslandConfig *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _reloadQueue = dispatch_queue_create("com.axs.island.preferences", DISPATCH_QUEUE_SERIAL);
        // 首次加载只读取快照，不广播变更，避免启动时误触发 Manager 的“开启欢迎 / 重复刷新”。
        [self axs_island_reloadAndNotify:NO];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self, axs_island_preferencesDidChange,
            (__bridge CFStringRef)AxsIslandPreferencesChanged, NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        dispatch_async(_reloadQueue, ^{ [self axs_island_reloadAndNotify:NO]; });
    }
    return self;
}

- (void)axs_island_reload {
    [self axs_island_reloadAndNotify:YES];
}

- (void)axs_island_reloadAndNotify:(BOOL)notify {
    @try {
        NSDictionary *loaded = axs_island_readPreferences();
        self.snapshot = [loaded isKindOfClass:[NSDictionary class]] ? loaded : @{};
    } @catch (NSException *e) {
        // 读取/解码失败时保留旧快照或空字典，绝不让后台队列异常拖垮 SpringBoard。
        if (!self.snapshot) self.snapshot = @{};
    }
    if (notify) {
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                [[NSNotificationCenter defaultCenter] postNotificationName:AxsIslandPreferencesChanged object:self];
            } @catch (NSException *e) {
                // 通知广播失败不影响配置读取。
            }
        });
    }
}

- (id)axs_island_valueForKey:(NSString *)key defaultValue:(id)defaultValue {
    id value = self.snapshot[key];
    return value ?: defaultValue;
}

- (BOOL)axs_island_boolForKey:(NSString *)key defaultValue:(BOOL)defaultValue {
    id value = self.snapshot[key];
    if ([value isKindOfClass:[NSNumber class]]) return [value boolValue];
    return defaultValue;
}

- (double)axs_island_doubleForKey:(NSString *)key defaultValue:(double)defaultValue {
    id value = self.snapshot[key];
    if ([value isKindOfClass:[NSNumber class]]) return [value doubleValue];
    return defaultValue;
}

- (NSInteger)axs_island_integerForKey:(NSString *)key defaultValue:(NSInteger)defaultValue {
    id value = self.snapshot[key];
    if ([value isKindOfClass:[NSNumber class]]) return [value integerValue];
    return defaultValue;
}

- (NSString *)axs_island_stringForKey:(NSString *)key defaultValue:(NSString *)defaultValue {
    id value = self.snapshot[key];
    if ([value isKindOfClass:[NSString class]] && [(NSString *)value length] > 0) {
        return (NSString *)value;
    }
    return defaultValue;
}

- (BOOL)axs_island_isEnabled {
    return [self axs_island_boolForKey:@"enabled" defaultValue:NO];
}

- (void)dealloc {
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            (__bridge const void *)self);
}

@end
