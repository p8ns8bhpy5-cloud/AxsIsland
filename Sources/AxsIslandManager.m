#import "AxsIslandManager.h"
#import "AxsIslandConfig.h"
#import "AxsIslandPreferences.h"
#import "AxsIslandRuntime.h"
#import "AxsIslandWindow.h"
#import "AxsIslandIslandView.h"
#import "AxsIslandActivity.h"
#import "AxsIslandPaths.h"

#import <objc/message.h>

@interface AxsIslandManager ()
@property (nonatomic, strong) AxsIslandWindow *window;
@property (nonatomic, strong) AxsIslandActivity *currentActivity;
@property (nonatomic, strong) NSTimer *collapseTimer;
@property (nonatomic, strong) NSTimer *hideTimer;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL activated;
@property (nonatomic, assign) BOOL didBootstrap;
@property (nonatomic, assign) BOOL wasEnabled;
@property (nonatomic, assign) BOOL liveObserverRegistered;
@property (nonatomic, assign) BOOL biometricObserverRegistered;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UIViewController *> *liveHostVCs;

- (void)axs_island_bootstrap;
- (void)axs_island_activate;
- (void)axs_island_installWindow;
- (void)axs_island_log:(NSString *)format, ...;
- (void)axs_island_registerNotifications;
- (void)axs_island_registerPrivateObservers;
- (void)axs_island_handleDarwinNotification:(NSString *)name;
- (void)axs_island_handleConfigChanged;
- (void)axs_island_presentWelcome;
- (void)axs_island_presentActivity:(AxsIslandActivity *)activity;
- (void)axs_island_endActivityWithIdentifier:(NSString *)identifier;
- (void)axs_island_scheduleCollapseForActivity:(AxsIslandActivity *)activity;
- (void)axs_island_scheduleHideForActivity:(AxsIslandActivity *)activity;
- (void)axs_island_hideCurrent;
- (void)axs_island_refreshAllStates;
- (void)axs_island_handleBattery;
- (void)axs_island_updateCharging;
- (void)axs_island_updateLowPower;
- (void)axs_island_updateRinger;
- (void)axs_island_handleBluetooth;
- (void)axs_island_updateBluetooth;
- (void)axs_island_updateWifi;
- (void)axs_island_updateAirplane;
- (void)axs_island_updateFocus;
- (void)axs_island_updateRotation;
- (void)axs_island_handleScreenshot:(NSNotification *)note;
- (void)axs_island_handleLockState;
- (void)axs_island_presentBiometric;
- (void)axs_island_handleActivityStart:(id)item update:(BOOL)update;
- (void)axs_island_handleActivityEnd:(id)item;
- (BOOL)axs_island_isNavigationBundle:(NSString *)bundleID;
- (NSString *)axs_island_bundleIDForDescriptor:(id)descriptor item:(id)item;
- (NSString *)axs_island_bundleNameForID:(NSString *)bundleID;
- (UIImage *)axs_island_iconForBundleID:(NSString *)bundleID;
- (UIView *)axs_island_hostViewForItem:(id)item descriptor:(id)descriptor bundleID:(NSString *)bundleID
                 viewController:(UIViewController **)outVC;
// 对齐样本 ACUIS 宿主：允许宿主视图与所在窗口共享触摸（respondsTo 探测后调用，不存在则跳过）。
- (void)axs_island_applyHostTouchSharing:(id)hostVC;
@end

#pragma mark - Darwin 通知 C 回调

static void axs_island_darwinCallback(CFNotificationCenterRef center, void *observer,
                                      CFStringRef name, const void *object, CFDictionaryRef userInfo) {
    AxsIslandManager *mgr = (__bridge AxsIslandManager *)observer;
    NSString *nameStr = name ? (__bridge NSString *)name : @"";
    dispatch_async(dispatch_get_main_queue(), ^{
        [mgr axs_island_handleDarwinNotification:nameStr];
    });
}

@implementation AxsIslandManager

+ (instancetype)axs_island_shared {
    static AxsIslandManager *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _liveHostVCs = [NSMutableDictionary dictionary];
    }
    return self;
}

#pragma mark - Safe forwarding（观察者协议未实现方法静默忽略）

// SBActivityManager / SBUIBiometricResource 的观察者协议包含一组本类未实现的回调
// （如 prominence 显著度更新等）。未识别 selector 若走 NSObject 默认转发，会抛
// doesNotRecognizeSelector 异常，未被 @try 捕获即 std::terminate 进安全模式
// （崩溃帧：_publishProminenceUpdate:item: → ___forwarding___ → _copyDescription
// → objc_exception_throw）。对照参考插件安全观察者口径：先查父类签名，仅对父类也
// 无法识别的 selector 返回空签名 v@:，交由 forwardInvocation 静默忽略，不抛异常。
- (NSMethodSignature *)methodSignatureForSelector:(SEL)aSelector {
    NSMethodSignature *signature = [super methodSignatureForSelector:aSelector];
    if (signature) return signature;
    return [NSMethodSignature signatureWithObjCTypes:"v@:"];
}

- (void)forwardInvocation:(NSInvocation *)anInvocation {
    // 未实现的观察者协议方法：静默忽略，不转发、不调用、不抛异常。
}

#pragma mark - Install

- (void)axs_island_install {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        // 延迟到 SpringBoard 启动稳定后再引导，避免在启动早期触碰 UIKit / 私有服务。
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                      dispatch_get_main_queue(), ^{
            [self axs_island_bootstrap];
        });
    });
}

// 引导：无论是否启用都先注册通知（含配置变更监听）；只有启用时才创建窗口与私有观察者。
- (void)axs_island_bootstrap {
    if (self.started) return;
    self.started = YES;
    @try {
        [self axs_island_log:@"boot begin (iOS %@)", [UIDevice currentDevice].systemVersion];
        axs_island_trace(@"boot begin");
        [self axs_island_registerNotifications];
        BOOL enabled = [[AxsIslandConfig axs_island_shared] axs_island_isEnabled];
        [self axs_island_log:@"boot config enabled=%d", enabled];
        axs_island_trace([NSString stringWithFormat:@"boot config enabled=%d", enabled]);
        if (enabled) {
            [self axs_island_activate];
        } else {
            [self axs_island_log:@"boot idle: disabled, window/observers not created"];
            axs_island_trace(@"boot idle disabled (no window/observers)");
        }
    } @catch (NSException *e) {
        [self axs_island_log:@"boot exception: %@ %@", e.name, e.reason];
        axs_island_trace([NSString stringWithFormat:@"boot exception %@ %@", e.name, e.reason]);
    } @finally {
        // 无论引导成功与否都标记完成，使后续真实配置变更能正常进入处理。
        self.didBootstrap = YES;
    }
}

// 激活：创建透明窗口、注册私有观察者、延迟刷新状态。幂等，可被配置变更重复调用。
- (void)axs_island_activate {
    if (self.activated) return;
    self.activated = YES;
    @try {
        [self axs_island_log:@"activate begin"];
        axs_island_trace(@"activate begin");
        [self axs_island_installWindow];
        [self axs_island_registerPrivateObservers];
        [self axs_island_log:@"activate window+observers ready"];
        axs_island_trace(@"activate window+observers ready");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                      dispatch_get_main_queue(), ^{
            @try {
                [self axs_island_refreshAllStates];
                [self axs_island_registerPrivateObservers];
                [self axs_island_log:@"activate refresh done"];
                axs_island_trace(@"activate delayed refresh done");
            } @catch (NSException *e) {
                [self axs_island_log:@"refresh exception: %@", e.reason];
                axs_island_trace([NSString stringWithFormat:@"refresh exception %@", e.reason]);
            }
        });
    } @catch (NSException *e) {
        // 激活失败时复位标志，允许下次配置变更重试；绝不让异常冒泡到 SpringBoard。
        self.activated = NO;
        [self axs_island_log:@"activate exception: %@ %@", e.name, e.reason];
        axs_island_trace([NSString stringWithFormat:@"activate exception %@ %@", e.name, e.reason]);
    }
}

- (void)axs_island_installWindow {
    if (self.window) return;
    @try {
        // 优先关联当前 UIWindowScene（对齐原半岛），找不到再回退 initWithFrame:。
        self.window = [AxsIslandWindow axs_island_windowWithPreferredScene];
        __weak typeof(self) weakSelf = self;
        self.window.onTapIsland = ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            @try {
                if (self.window.islandExpanded) {
                    [self.window axs_island_setExpanded:NO animated:YES];
                    [self.collapseTimer invalidate];
                    self.collapseTimer = nil;
                } else {
                    [self.window axs_island_setExpanded:YES animated:YES];
                    [self.collapseTimer invalidate];
                    self.collapseTimer = nil;
                    [self.hideTimer invalidate];
                    self.hideTimer = nil;
                }
            } @catch (NSException *e) {
                [self axs_island_log:@"tap handler exception: %@", e.reason];
            }
        };
        self.window.onSwipeUp = ^{
            __strong typeof(weakSelf) self = weakSelf;
            @try { [self axs_island_hideCurrent]; }
            @catch (NSException *e) { [self axs_island_log:@"swipe handler exception: %@", e.reason]; }
        };
        [self axs_island_log:@"window created"];
        axs_island_trace([NSString stringWithFormat:@"window created scene=%@",
                          self.window.windowScene ? @"yes" : @"nil"]);
    } @catch (NSException *e) {
        // 窗口创建失败时保持 nil：后续向 nil 发消息均为安全空操作，插件静默不显示但不拖垮 SpringBoard。
        self.window = nil;
        [self axs_island_log:@"window create exception: %@ %@", e.name, e.reason];
        axs_island_trace([NSString stringWithFormat:@"window create exception %@ %@", e.name, e.reason]);
    }
}

#pragma mark - Logging

- (void)axs_island_log:(NSString *)format, ... {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"diagnostics" defaultValue:YES]) return;
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSLog(@"[AxsIsland] %@", msg);
}

#pragma mark - Notifications

- (void)axs_island_registerNotifications {
    // Darwin 通知
    NSArray<NSString *> *darwinNames = @[
        @"com.apple.springboard.lockstate",
        @"com.apple.springboard.ringerstate",
        @"com.apple.springboard.hasBlankedScreen",
        @"com.apple.system.config.network_change",
        @"com.apple.focus",
        @"com.apple.LocalAuthentication.ui.presented",
        @"com.apple.LocalAuthentication.ui.dismissed",
    ];
    for (NSString *name in darwinNames) {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        (__bridge const void *)self, axs_island_darwinCallback,
                                        (__bridge CFStringRef)name, NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    }

    // NSNotificationCenter
    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(axs_island_handleScreenshot:)
               name:UIApplicationUserDidTakeScreenshotNotification object:nil];
    [nc addObserver:self selector:@selector(axs_island_handleBattery)
               name:UIDeviceBatteryStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(axs_island_handleBattery)
               name:UIDeviceBatteryLevelDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(axs_island_handleBluetooth)
               name:@"BluetoothPowerChangedNotification" object:nil];
    [nc addObserver:self selector:@selector(axs_island_handleConfigChanged)
               name:AxsIslandPreferencesChanged object:nil];
}

- (void)axs_island_handleDarwinNotification:(NSString *)name {
    @try {
        if (![[AxsIslandConfig axs_island_shared] axs_island_isEnabled]) return;

        if ([name isEqualToString:@"com.apple.springboard.lockstate"]) {
            [self axs_island_handleLockState];
        } else if ([name isEqualToString:@"com.apple.springboard.ringerstate"]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                @try { [self axs_island_updateRinger]; }
                @catch (NSException *e) { [self axs_island_log:@"ringer exception: %@", e.reason]; }
            });
        } else if ([name isEqualToString:@"com.apple.system.config.network_change"]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                @try { [self axs_island_updateWifi]; [self axs_island_updateAirplane]; }
                @catch (NSException *e) { [self axs_island_log:@"network exception: %@", e.reason]; }
            });
        } else if ([name isEqualToString:@"com.apple.focus"]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                @try { [self axs_island_updateFocus]; }
                @catch (NSException *e) { [self axs_island_log:@"focus exception: %@", e.reason]; }
            });
        } else if ([name isEqualToString:@"com.apple.LocalAuthentication.ui.presented"]) {
            [self axs_island_presentBiometric];
        } else if ([name isEqualToString:@"com.apple.LocalAuthentication.ui.dismissed"]) {
            [self axs_island_endActivityWithIdentifier:@"biometric"];
        } else if ([name isEqualToString:@"com.apple.springboard.hasBlankedScreen"]) {
            // 屏幕熄灭时收起岛。
            [self axs_island_hideCurrent];
        }
    } @catch (NSException *e) {
        [self axs_island_log:@"darwin handler exception: %@ %@", e.name, e.reason];
    }
}

- (void)axs_island_handleConfigChanged {
    @try {
        if (!self.didBootstrap) {
            // 引导尚未完成（例如 Config 初始化阶段的首次广播）：只同步开关状态，
            // 不弹欢迎、不重复刷新，避免启动期多余的 UI 与私有服务调用。
            self.wasEnabled = [[AxsIslandConfig axs_island_shared] axs_island_isEnabled];
            return;
        }
        BOOL enabled = [[AxsIslandConfig axs_island_shared] axs_island_isEnabled];
        axs_island_trace([NSString stringWithFormat:@"config changed enabled=%d wasEnabled=%d",
                          enabled, self.wasEnabled]);
        if (!enabled) {
            self.wasEnabled = NO;
            [self axs_island_hideCurrent];
            [self.collapseTimer invalidate];
            [self.hideTimer invalidate];
        } else {
            BOOL justEnabled = !self.wasEnabled;
            self.wasEnabled = YES;
            axs_island_trace([NSString stringWithFormat:@"config enable branch justEnabled=%d", justEnabled]);
            [self axs_island_activate];
            [self.window axs_island_relayout];
            [self axs_island_refreshAllStates];
            // 仅在“关闭→开启”时给一次可见反馈，便于确认插件已生效；改其他配置不重复弹。
            if (justEnabled && !self.currentActivity) {
                [self axs_island_presentWelcome];
                axs_island_trace(@"presentWelcome");
            }
        }
    } @catch (NSException *e) {
        [self axs_island_log:@"config changed exception: %@ %@", e.name, e.reason];
        axs_island_trace([NSString stringWithFormat:@"config changed exception %@ %@", e.name, e.reason]);
    }
}

- (void)axs_island_presentWelcome {
    AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindGeneric
                                                             identifier:@"welcome"
                                                                  title:@"灵动半岛已开启"
                                                               subtitle:@"通知与实时活动将显示在这里"
                                                                   icon:[UIImage systemImageNamed:@"checkmark.circle.fill"]];
    a.duration = 2.4;
    a.tintColor = [UIColor systemGreenColor];
    [self axs_island_presentActivity:a];
}

#pragma mark - Private observers (SBActivityManager / SBUIBiometricResource)

- (void)axs_island_registerPrivateObservers {
    if (!self.liveObserverRegistered) {
        @try {
            id mgr = [AxsIslandRuntime axs_island_sharedInstance:@"SBActivityManager"];
            [self axs_island_log:@"SBActivityManager lookup: %@", mgr ? @"ok" : @"nil"];
            axs_island_trace([NSString stringWithFormat:@"SBActivityManager lookup %@", mgr ? @"ok" : @"nil"]);
            if (mgr && [AxsIslandRuntime axs_island_responds:mgr sel:@selector(addObserver:)]) {
                [AxsIslandRuntime axs_island_call:mgr sel:@selector(addObserver:) arg:self];
                self.liveObserverRegistered = YES;
                [self axs_island_log:@"SBActivityManager observer registered"];
                axs_island_trace(@"SBActivityManager observer registered");
            } else {
                [self axs_island_log:@"SBActivityManager unavailable (will retry)"];
                axs_island_trace(@"SBActivityManager unavailable");
            }
        } @catch (NSException *e) {
            [self axs_island_log:@"SBActivityManager register exception: %@ %@", e.name, e.reason];
            axs_island_trace([NSString stringWithFormat:@"SBActivityManager exception %@ %@", e.name, e.reason]);
        }
    }
    if (!self.biometricObserverRegistered) {
        @try {
            id res = [AxsIslandRuntime axs_island_sharedInstance:@"SBUIBiometricResource"];
            [self axs_island_log:@"SBUIBiometricResource lookup: %@", res ? @"ok" : @"nil"];
            axs_island_trace([NSString stringWithFormat:@"SBUIBiometricResource lookup %@", res ? @"ok" : @"nil"]);
            if (res && [AxsIslandRuntime axs_island_responds:res sel:@selector(addObserver:)]) {
                [AxsIslandRuntime axs_island_call:res sel:@selector(addObserver:) arg:self];
                self.biometricObserverRegistered = YES;
                [self axs_island_log:@"SBUIBiometricResource observer registered"];
                axs_island_trace(@"SBUIBiometricResource observer registered");
            } else {
                [self axs_island_log:@"SBUIBiometricResource unavailable (Darwin fallback active)"];
                axs_island_trace(@"SBUIBiometricResource unavailable (Darwin fallback)");
            }
        } @catch (NSException *e) {
            [self axs_island_log:@"SBUIBiometricResource register exception: %@ %@", e.name, e.reason];
            axs_island_trace([NSString stringWithFormat:@"SBUIBiometricResource exception %@ %@", e.name, e.reason]);
        }
    }
}

// SBActivityObserver 回调（运行时由 SBActivityManager 调用；系统直接回调，必须吞掉异常）
// 协议方法：是否处理该活动项，对照参考样本恒返回 YES（允许上岛）。
- (BOOL)shouldHandleActivityItem:(id)activityItem { return YES; }
- (void)activityDidStart:(id)activityItem {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { [self axs_island_handleActivityStart:activityItem update:NO]; }
        @catch (NSException *e) { [self axs_island_log:@"activityDidStart exception: %@", e.reason]; }
    });
}
- (void)activityDidUpdate:(id)activityItem {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { [self axs_island_handleActivityStart:activityItem update:YES]; }
        @catch (NSException *e) { [self axs_island_log:@"activityDidUpdate exception: %@", e.reason]; }
    });
}
- (void)activityDidEnd:(id)activityItem {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { [self axs_island_handleActivityEnd:activityItem]; }
        @catch (NSException *e) { [self axs_island_log:@"activityDidEnd exception: %@", e.reason]; }
    });
}
- (void)activityDidDismiss:(id)activityItem {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try { [self axs_island_handleActivityEnd:activityItem]; }
        @catch (NSException *e) { [self axs_island_log:@"activityDidDismiss exception: %@", e.reason]; }
    });
}

// SBUIBiometricResource 回调（补充，主要依赖 LocalAuthentication Darwin 通知）。
// 注意：observeEvent: 的第二个参数是系统事件枚举整数（NSInteger），不是对象；
// 若声明成 (id)，ARC 会对这个小整数做 objc_retain，解引用 0x0c/0x1d 这类地址直接
// EXC_BAD_ACCESS 进安全模式（崩溃帧：_notifyObserversOfEvent: → objc_retain）。
- (void)biometricResource:(id)resource observeEvent:(NSInteger)event {
    @try {
        [self axs_island_log:@"biometricResource observeEvent: %ld", (long)event];
    } @catch (NSException *e) {
        [self axs_island_log:@"biometric callback exception: %@", e.reason];
    }
}

#pragma mark - Activity scheduling

- (void)axs_island_presentActivity:(AxsIslandActivity *)activity {
    @try {
        if (![[AxsIslandConfig axs_island_shared] axs_island_isEnabled]) return;
        if (!activity) return;
        if (!self.window) {
            // 窗口尚未创建（理论上 activate 已创建），尝试补建一次。
            [self axs_island_installWindow];
            if (!self.window) return;
        }

        // 同一活动已在显示时只刷新内容，不重播入场动画、不重置自动收起计时。
        if (self.currentActivity && [self.currentActivity.identifier isEqualToString:activity.identifier]) {
            self.currentActivity = activity;
            [self.window.islandView axs_island_configureWithActivity:activity];
            return;
        }

        [self.collapseTimer invalidate];
        [self.hideTimer invalidate];

        // 释放上一个 Live Activity 宿主 VC。
        if (self.currentActivity.identifier && self.currentActivity.hostedView) {
            UIViewController *oldVC = self.liveHostVCs[self.currentActivity.identifier];
            if (oldVC) {
                [oldVC.view removeFromSuperview];
                [self.liveHostVCs removeObjectForKey:self.currentActivity.identifier];
            }
        }

        self.currentActivity = activity;
        BOOL expanded = activity.preferExpanded || !activity.persistent;
        [self.window axs_island_presentActivity:activity expanded:expanded];
        [self axs_island_log:@"present [%@] %@ / %@ (persistent=%d)", activity.identifier, activity.title, activity.subtitle, activity.persistent];

        [self axs_island_scheduleCollapseForActivity:activity];
    } @catch (NSException *e) {
        [self axs_island_log:@"present exception: %@ %@", e.name, e.reason];
    }
}

- (void)axs_island_endActivityWithIdentifier:(NSString *)identifier {
    if (identifier.length == 0) return;
    if (self.currentActivity && [self.currentActivity.identifier isEqualToString:identifier]) {
        [self axs_island_hideCurrent];
    }
    UIViewController *vc = self.liveHostVCs[identifier];
    if (vc) {
        [vc.view removeFromSuperview];
        [self.liveHostVCs removeObjectForKey:identifier];
    }
}

- (void)axs_island_scheduleCollapseForActivity:(AxsIslandActivity *)activity {
    [self.collapseTimer invalidate];
    __weak typeof(self) weakSelf = self;
    NSTimeInterval delay = activity.persistent ? 4.0 : MAX(1.5, activity.duration);
    self.collapseTimer = [NSTimer scheduledTimerWithTimeInterval:delay repeats:NO block:^(NSTimer *t) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (self.currentActivity == activity) {
            [self.window axs_island_setExpanded:NO animated:YES];
            if (!activity.persistent) {
                [self axs_island_scheduleHideForActivity:activity];
            }
        }
    }];
}

- (void)axs_island_scheduleHideForActivity:(AxsIslandActivity *)activity {
    [self.hideTimer invalidate];
    __weak typeof(self) weakSelf = self;
    self.hideTimer = [NSTimer scheduledTimerWithTimeInterval:1.6 repeats:NO block:^(NSTimer *t) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (self.currentActivity == activity) [self axs_island_hideCurrent];
    }];
}

- (void)axs_island_hideCurrent {
    [self.collapseTimer invalidate];
    [self.hideTimer invalidate];
    self.collapseTimer = nil;
    self.hideTimer = nil;
    if (self.currentActivity.hostedView && self.currentActivity.identifier) {
        UIViewController *vc = self.liveHostVCs[self.currentActivity.identifier];
        if (vc) {
            [vc.view removeFromSuperview];
            [self.liveHostVCs removeObjectForKey:self.currentActivity.identifier];
        }
    }
    self.currentActivity = nil;
    [self.window axs_island_dismissAnimated:YES];
}

#pragma mark - State refresh

- (void)axs_island_refreshAllStates {
    // 启动/开启时只恢复“持续型状态”；蓝牙、Wi-Fi 属于变化事件，由系统通知驱动，避免开启即连续刷屏。
    // 每个状态独立保护：任一私有服务在当前系统版本不可用/抛异常，都不影响其它状态与 SpringBoard。
    NSArray<NSString *> *steps = @[@"charging", @"lowpower", @"ringer", @"airplane", @"focus", @"rotation"];
    NSArray *blocks = @[
        ^{ [self axs_island_updateCharging]; },
        ^{ [self axs_island_updateLowPower]; },
        ^{ [self axs_island_updateRinger]; },
        ^{ [self axs_island_updateAirplane]; },
        ^{ [self axs_island_updateFocus]; },
        ^{ [self axs_island_updateRotation]; },
    ];
    axs_island_trace(@"refresh begin");
    [steps enumerateObjectsUsingBlock:^(NSString *name, NSUInteger idx, BOOL *stop) {
        axs_island_trace([NSString stringWithFormat:@"refresh step %@ begin", name]);
        @try {
            ((void (^)(void))blocks[idx])();
        } @catch (NSException *e) {
            [self axs_island_log:@"refresh %@ exception: %@", name, e.reason];
            axs_island_trace([NSString stringWithFormat:@"refresh %@ exception %@", name, e.reason]);
        }
        axs_island_trace([NSString stringWithFormat:@"refresh step %@ done", name]);
    }];
    axs_island_trace(@"refresh done");
}

#pragma mark - Charging / Battery

- (void)axs_island_handleBattery {
    @try {
        [self axs_island_updateCharging];
        [self axs_island_updateLowPower];
    } @catch (NSException *e) {
        [self axs_island_log:@"battery exception: %@", e.reason];
    }
}

- (void)axs_island_updateCharging {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actCharging" defaultValue:YES]) return;
    UIDevice *device = [UIDevice currentDevice];
    [device setBatteryMonitoringEnabled:YES];
    UIDeviceBatteryState state = device.batteryState;
    BOOL charging = (state == UIDeviceBatteryStateCharging || state == UIDeviceBatteryStateFull);
    if (charging) {
        NSInteger level = (NSInteger)round(device.batteryLevel * 100);
        NSString *subtitle = state == UIDeviceBatteryStateFull ? @"已充满" : [NSString stringWithFormat:@"%ld%% · 充电中", (long)level];
        AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindCharging
                                                         identifier:@"charging"
                                                              title:@"充电"
                                                           subtitle:subtitle
                                                               icon:[UIImage systemImageNamed:@"battery.100.bolt"]];
        a.persistent = YES;
        a.tintColor = [UIColor systemGreenColor];
        [self axs_island_presentActivity:a];
    } else {
        [self axs_island_endActivityWithIdentifier:@"charging"];
    }
}

- (void)axs_island_updateLowPower {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actLowBattery" defaultValue:YES]) return;
    BOOL lowPowerMode = [NSProcessInfo processInfo].isLowPowerModeEnabled;
    UIDevice *device = [UIDevice currentDevice];
    [device setBatteryMonitoringEnabled:YES];
    BOOL lowBattery = device.batteryLevel >= 0 && device.batteryLevel <= 0.20 &&
                      device.batteryState != UIDeviceBatteryStateCharging;
    if (lowPowerMode || lowBattery) {
        AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindLowBattery
                                                         identifier:@"lowpower"
                                                              title:@"低电量模式"
                                                           subtitle:lowPowerMode ? @"低电量模式已开启" : @"电量不足 20%"
                                                               icon:[UIImage systemImageNamed:@"battery.25"]];
        a.persistent = YES;
        a.tintColor = [UIColor systemYellowColor];
        [self axs_island_presentActivity:a];
    } else {
        [self axs_island_endActivityWithIdentifier:@"lowpower"];
    }
}

#pragma mark - Ringer

- (void)axs_island_updateRinger {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actRinger" defaultValue:YES]) return;
    id control = [AxsIslandRuntime axs_island_sharedInstance:@"SBRingerControl"];
    BOOL muted = NO;
    if (control) {
        NSArray<NSString *> *candidates = @[@"isRingerMuted", @"ringerMuted", @"isMuted", @"muted", @"ringerState"];
        for (NSString *selName in candidates) {
            SEL sel = NSSelectorFromString(selName);
            if ([AxsIslandRuntime axs_island_responds:control sel:sel]) {
                id value = [AxsIslandRuntime axs_island_call:control sel:sel];
                if ([value isKindOfClass:[NSNumber class]]) {
                    muted = [value boolValue];
                    break;
                }
            }
        }
    }
    [self axs_island_log:@"ringer muted=%d (control=%@)", muted, control ? @"yes" : @"no"];
    if (muted) {
        AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindRinger
                                                         identifier:@"ringer"
                                                              title:@"静音模式"
                                                           subtitle:@"铃声已关闭"
                                                               icon:[UIImage systemImageNamed:@"bell.slash.fill"]];
        a.persistent = YES;
        a.tintColor = [UIColor systemOrangeColor];
        [self axs_island_presentActivity:a];
    } else {
        [self axs_island_endActivityWithIdentifier:@"ringer"];
    }
}

#pragma mark - Bluetooth

- (void)axs_island_handleBluetooth {
    @try { [self axs_island_updateBluetooth]; }
    @catch (NSException *e) { [self axs_island_log:@"bluetooth exception: %@", e.reason]; }
}

- (void)axs_island_updateBluetooth {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actBluetooth" defaultValue:YES]) return;
    id mgr = [AxsIslandRuntime axs_island_sharedInstance:@"BluetoothManager"];
    BOOL powered = NO;
    if (mgr) {
        NSArray<NSString *> *candidates = @[@"poweredOn", @"isPoweredOn", @"enabled", @"isEnabled", @"powered"];
        for (NSString *selName in candidates) {
            SEL sel = NSSelectorFromString(selName);
            if ([AxsIslandRuntime axs_island_responds:mgr sel:sel]) {
                id value = [AxsIslandRuntime axs_island_call:mgr sel:sel];
                if ([value isKindOfClass:[NSNumber class]]) {
                    powered = [value boolValue];
                    break;
                }
            }
        }
    }
    AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindBluetooth
                                                     identifier:@"bluetooth"
                                                          title:@"蓝牙"
                                                       subtitle:powered ? @"蓝牙已开启" : @"蓝牙已关闭"
                                                           icon:[UIImage systemImageNamed:@"bluetooth"]];
    a.duration = 2.5;
    a.tintColor = [UIColor systemBlueColor];
    [self axs_island_presentActivity:a];
}

#pragma mark - Wi-Fi / Airplane

- (void)axs_island_updateWifi {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actWifi" defaultValue:YES]) return;
    id mgr = [AxsIslandRuntime axs_island_sharedInstance:@"SBWiFiManager"];
    BOOL enabled = YES;
    NSString *network = nil;
    if (mgr) {
        NSArray<NSString *> *enabledSels = @[@"isWiFiEnabled", @"wifiEnabled", @"isEnabled", @"enabled"];
        for (NSString *selName in enabledSels) {
            SEL sel = NSSelectorFromString(selName);
            if ([AxsIslandRuntime axs_island_responds:mgr sel:sel]) {
                id value = [AxsIslandRuntime axs_island_call:mgr sel:sel];
                if ([value isKindOfClass:[NSNumber class]]) { enabled = [value boolValue]; break; }
            }
        }
        network = [AxsIslandRuntime axs_island_call:mgr sel:@selector(currentNetworkName)];
        if (![network isKindOfClass:[NSString class]]) network = nil;
    }
    NSString *subtitle = enabled ? (network.length ? [NSString stringWithFormat:@"已连接 %@", network] : @"Wi-Fi 已开启") : @"Wi-Fi 已关闭";
    AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindWifi
                                                     identifier:@"wifi"
                                                          title:@"Wi-Fi"
                                                       subtitle:subtitle
                                                           icon:[UIImage systemImageNamed:@"wifi"]];
    a.duration = 2.8;
    a.tintColor = [UIColor systemBlueColor];
    [self axs_island_presentActivity:a];
}

- (void)axs_island_updateAirplane {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actAirplane" defaultValue:YES]) return;
    id mgr = [AxsIslandRuntime axs_island_sharedInstance:@"SBWiFiManager"];
    BOOL airplane = NO;
    if (mgr) {
        NSArray<NSString *> *candidates = @[@"airplaneModeEnabled", @"isAirplaneModeEnabled", @"airplaneMode"];
        for (NSString *selName in candidates) {
            SEL sel = NSSelectorFromString(selName);
            if ([AxsIslandRuntime axs_island_responds:mgr sel:sel]) {
                id value = [AxsIslandRuntime axs_island_call:mgr sel:sel];
                if ([value isKindOfClass:[NSNumber class]]) { airplane = [value boolValue]; break; }
            }
        }
    }
    if (airplane) {
        AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindAirplane
                                                         identifier:@"airplane"
                                                              title:@"飞行模式"
                                                           subtitle:@"飞行模式已开启"
                                                               icon:[UIImage systemImageNamed:@"airplane"]];
        a.duration = 2.8;
        a.tintColor = [UIColor systemOrangeColor];
        [self axs_island_presentActivity:a];
    }
}

#pragma mark - Focus

- (void)axs_island_updateFocus {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actFocus" defaultValue:YES]) return;
    id service = [AxsIslandRuntime axs_island_sharedInstance:@"DNDStateService"];
    BOOL active = NO;
    if (service) {
        NSArray<NSString *> *candidates = @[@"isActive", @"active", @"isDNDActive", @"currentState"];
        for (NSString *selName in candidates) {
            SEL sel = NSSelectorFromString(selName);
            if ([AxsIslandRuntime axs_island_responds:service sel:sel]) {
                id value = [AxsIslandRuntime axs_island_call:service sel:sel];
                if ([value isKindOfClass:[NSNumber class]]) { active = [value boolValue]; break; }
                if ([value respondsToSelector:@selector(boolValue)]) { active = [value boolValue]; break; }
            }
        }
    }
    if (active) {
        AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindFocus
                                                         identifier:@"focus"
                                                              title:@"专注模式"
                                                           subtitle:@"勿扰已开启"
                                                               icon:[UIImage systemImageNamed:@"moon.fill"]];
        a.duration = 2.8;
        a.tintColor = [UIColor systemIndigoColor];
        [self axs_island_presentActivity:a];
    }
}

#pragma mark - Rotation lock

- (void)axs_island_updateRotation {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actRotation" defaultValue:YES]) return;
    id mgr = [AxsIslandRuntime axs_island_sharedInstance:@"SBOrientationLockManager"];
    BOOL locked = NO;
    if (mgr) {
        NSArray<NSString *> *candidates = @[@"isOrientationLockEnabled", @"orientationLockEnabled", @"isLocked", @"lockEnabled"];
        for (NSString *selName in candidates) {
            SEL sel = NSSelectorFromString(selName);
            if ([AxsIslandRuntime axs_island_responds:mgr sel:sel]) {
                id value = [AxsIslandRuntime axs_island_call:mgr sel:sel];
                if ([value isKindOfClass:[NSNumber class]]) { locked = [value boolValue]; break; }
            }
        }
    }
    if (locked) {
        AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindRotation
                                                         identifier:@"rotation"
                                                              title:@"竖排方向锁定"
                                                           subtitle:@"已锁定"
                                                               icon:[UIImage systemImageNamed:@"lock.rotation"]];
        a.duration = 2.6;
        a.tintColor = [UIColor systemGrayColor];
        [self axs_island_presentActivity:a];
    }
}

#pragma mark - Screenshot / Unlock

- (void)axs_island_handleScreenshot:(NSNotification *)note {
    @try {
        if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actScreenshot" defaultValue:YES]) return;
        AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindScreenshot
                                                         identifier:@"screenshot"
                                                              title:@"已截屏"
                                                           subtitle:@"截图已保存到相册"
                                                               icon:[UIImage systemImageNamed:@"camera.viewfinder"]];
        a.duration = 2.6;
        a.tintColor = [UIColor systemTealColor];
        [self axs_island_presentActivity:a];
    } @catch (NSException *e) {
        [self axs_island_log:@"screenshot exception: %@", e.reason];
    }
}

- (void)axs_island_handleLockState {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actUnlock" defaultValue:YES]) return;
    id lockMgr = [AxsIslandRuntime axs_island_sharedInstance:@"SBLockScreenManager"];
    BOOL locked = YES;
    if (lockMgr) {
        NSArray<NSString *> *candidates = @[@"isUILocked", @"isDeviceLocked", @"isUserLocked", @"locked"];
        for (NSString *selName in candidates) {
            SEL sel = NSSelectorFromString(selName);
            if ([AxsIslandRuntime axs_island_responds:lockMgr sel:sel]) {
                id value = [AxsIslandRuntime axs_island_call:lockMgr sel:sel];
                if ([value isKindOfClass:[NSNumber class]]) {
                    locked = [value boolValue];
                    break;
                }
            }
        }
    }
    if (!locked) {
        AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindUnlock
                                                         identifier:@"unlock"
                                                              title:@"欢迎回来"
                                                           subtitle:@"已解锁"
                                                               icon:[UIImage systemImageNamed:@"lock.open.fill"]];
        a.duration = 2.2;
        a.tintColor = [UIColor systemGreenColor];
        [self axs_island_presentActivity:a];
    }
}

#pragma mark - Biometric (Face ID / Touch ID) —— 修复“显示太大”

- (void)axs_island_presentBiometric {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"actBiometrics" defaultValue:YES]) return;

    BOOL touchID = NO;
    id resource = [AxsIslandRuntime axs_island_sharedInstance:@"SBUIBiometricResource"];
    if (resource) {
        id value = [AxsIslandRuntime axs_island_call:resource sel:@selector(biometricTouchID)];
        if ([value isKindOfClass:[NSNumber class]]) touchID = [value boolValue];
    }
    // iPhone 13 等 Face ID 设备在取不到状态时默认 Face ID。
    NSString *name = touchID ? @"Touch ID" : @"Face ID";
    NSString *symbol = touchID ? @"touchid" : @"faceid";

    AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindBiometric
                                                     identifier:@"biometric"
                                                          title:name
                                                       subtitle:@"正在验证…"
                                                           icon:[UIImage systemImageNamed:symbol]];
    a.persistent = YES;       // 直到 LocalAuthentication.ui.dismissed
    a.preferExpanded = YES;
    a.tintColor = [UIColor systemGreenColor];
    [self axs_island_presentActivity:a];
    [self axs_island_log:@"biometric presented: %@", name];
}

#pragma mark - Live Activity / Navigation —— 修复“导航无法上岛”

- (void)axs_island_handleActivityStart:(id)item update:(BOOL)update {
    if (![[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"liveActivities" defaultValue:YES]) return;
    if (!item) return;

    NSString *activityID = [AxsIslandRuntime axs_island_call:item sel:@selector(activityIdentifier)];
    if (![activityID isKindOfClass:[NSString class]] || activityID.length == 0) {
        id descriptor = [AxsIslandRuntime axs_island_call:item sel:@selector(descriptor)];
        activityID = [AxsIslandRuntime axs_island_call:descriptor sel:@selector(activityIdentifier)];
    }
    id descriptor = [AxsIslandRuntime axs_island_call:item sel:@selector(descriptor)];
    NSString *bundleID = [self axs_island_bundleIDForDescriptor:descriptor item:item];

    [self axs_island_log:@"activity %@ id=%@ bundle=%@ item=%@ descriptor=%@ update=%d",
        update ? @"update" : @"start", activityID, bundleID,
        NSStringFromClass([item class]), NSStringFromClass([descriptor class]), update];
    axs_island_trace([NSString stringWithFormat:@"activity start id=%@ bundle=%@", activityID, bundleID]);

    // 宿主视图会自行监听 activity 更新；已在显示时不重复创建宿主，避免闪烁/泄漏。
    if (update && self.currentActivity &&
        [self.currentActivity.identifier isEqualToString:activityID]) {
        return;
    }

    BOOL navigation = [self axs_island_isNavigationBundle:bundleID];
    BOOL minimizedEnabled = [[AxsIslandConfig axs_island_shared] axs_island_boolForKey:@"liveMinimized" defaultValue:YES];

    // “最小化视图”关闭时，普通实时活动不驻留紧凑胶囊；导航是核心场景仍上岛（由总开关 liveActivities 统一关闭）。
    // 过滤必须在创建系统宿主视图之前，避免为被跳过的活动创建昂贵的私有宿主。
    if (!navigation && !minimizedEnabled) {
        [self axs_island_log:@"activity skipped (minimized view off): id=%@ bundle=%@", activityID, bundleID];
        return;
    }

    // 宿主视图（App 自己的实时活动视图，含导航转向信息）。
    UIViewController *hostVC = nil;
    UIView *hostView = [self axs_island_hostViewForItem:item descriptor:descriptor bundleID:bundleID viewController:&hostVC];

    NSString *appName = [self axs_island_bundleNameForID:bundleID];
    UIImage *appIcon = [self axs_island_iconForBundleID:bundleID];
    if (!appIcon) appIcon = [UIImage systemImageNamed:@"app.fill"];

    // 保证最终 identifier 非空，作为宿主 VC 字典与结束清理的统一 key。
    NSString *finalID = activityID.length ? activityID
                        : (bundleID.length ? bundleID
                        : [NSString stringWithFormat:@"live-%@", NSUUID.UUID.UUIDString]);
    AxsIslandActivity *a = [AxsIslandActivity axs_island_activityWithKind:AxsIslandActivityKindLiveActivity
                                                 identifier:finalID
                                                      title:appName.length ? appName : @"实时活动"
                                                   subtitle:navigation ? @"导航进行中" : @"实时活动"
                                                       icon:appIcon];
    a.hostedView = hostView;
    a.persistent = YES;
    // 实时活动统一以紧凑小胶囊起步：小胶囊优先嵌入系统活动视图（直接显示内容），
    // 系统视图取不到时再回退图标 + 一行文字；点击胶囊可手动展开完整卡片。
    a.preferExpanded = NO;
    a.tintColor = navigation ? [UIColor systemBlueColor] : [UIColor systemGrayColor];

    // 只要创建了宿主 VC 就必须由字典强持有，避免 VC 释放后其 view 成为野指针。
    if (hostVC) {
        self.liveHostVCs[finalID] = hostVC;
    }
    [self axs_island_presentActivity:a];
}

- (void)axs_island_handleActivityEnd:(id)item {
    NSString *activityID = [AxsIslandRuntime axs_island_call:item sel:@selector(activityIdentifier)];
    if (![activityID isKindOfClass:[NSString class]]) {
        id descriptor = [AxsIslandRuntime axs_island_call:item sel:@selector(descriptor)];
        activityID = [AxsIslandRuntime axs_island_call:descriptor sel:@selector(activityIdentifier)];
    }
    [self axs_island_log:@"activity end id=%@", activityID];
    if ([activityID isKindOfClass:[NSString class]] && activityID.length) {
        [self axs_island_endActivityWithIdentifier:activityID];
    }
}

- (BOOL)axs_island_isNavigationBundle:(NSString *)bundleID {
    if (bundleID.length == 0) return NO;
    NSString *lower = bundleID.lowercaseString;
    NSArray<NSString *> *markers = @[
        @"baidu.map", @"baidumap", @"baidu.mapclient",
        @"autonavi", @"amap", @"gaode",
        @"tencent.map", @"qqmap", @"qqmapclient",
        @"googlemaps", @"waze", @"kakaonavi", @"naver.map",
        @"navi", @"navigation", @"navinfo"
    ];
    for (NSString *m in markers) {
        if ([lower containsString:m]) return YES;
    }
    return NO;
}

// 实时活动 descriptor / item 在不同 iOS 版本上的包标识选择器不一致，按候选顺序运行时探测，
// 任一命中即返回；owningBundleIdentifiers 为数组时取首个元素。全部取不到返回空串。
- (NSString *)axs_island_bundleIDForDescriptor:(id)descriptor item:(id)item {
    NSArray<NSString *> *sels = @[
        @"bundleIdentifier", @"applicationIdentifier", @"targetBundleIdentifier",
        @"platterTargetBundleIdentifier", @"launchBundleIdentifier"
    ];
    NSArray<id> *sources = @[descriptor ?: NSNull.null, item ?: NSNull.null];
    for (id obj in sources) {
        if (obj == NSNull.null) continue;
        for (NSString *name in sels) {
            id v = [AxsIslandRuntime axs_island_call:obj sel:NSSelectorFromString(name)];
            if ([v isKindOfClass:[NSString class]]) {
                NSString *sv = (NSString *)v;
                if (sv.length > 0) return sv;
            }
        }
        id owners = [AxsIslandRuntime axs_island_call:obj sel:@selector(owningBundleIdentifiers)];
        if ([owners isKindOfClass:[NSArray class]]) {
            NSArray *arr = (NSArray *)owners;
            if (arr.count > 0) {
                id first = arr[0];
                if ([first isKindOfClass:[NSString class]] && [(NSString *)first length] > 0) return first;
            }
        }
    }
    return @"";
}

- (NSString *)axs_island_bundleNameForID:(NSString *)bundleID {
    if (bundleID.length == 0) return nil;
    id proxy = [AxsIslandRuntime axs_island_invokeClass:@"LSApplicationProxy"
                                             sel:@selector(applicationProxyForIdentifier:)
                                            args:@[bundleID]];
    if (!proxy) return nil;
    NSString *name = [AxsIslandRuntime axs_island_call:proxy sel:@selector(localizedName)];
    return [name isKindOfClass:[NSString class]] ? name : nil;
}

- (UIImage *)axs_island_iconForBundleID:(NSString *)bundleID {
    if (bundleID.length == 0) return nil;
    id proxy = [AxsIslandRuntime axs_island_invokeClass:@"LSApplicationProxy"
                                             sel:@selector(applicationProxyForIdentifier:)
                                            args:@[bundleID]];
    if (!proxy) return nil;
    NSData *iconData = [AxsIslandRuntime axs_island_call:proxy sel:@selector(iconData)];
    if ([iconData isKindOfClass:[NSData class]] && iconData.length > 0) {
        UIImage *img = [UIImage imageWithData:iconData];
        if (img) return img;
    }
    return nil;
}

// 允许宿主活动视图与半岛窗口共享触摸；系统私有方法存在才调用，不存在静默跳过。
- (void)axs_island_applyHostTouchSharing:(id)hostVC {
    @try {
        SEL sel = @selector(setShouldShareTouchesWithHost:);
        if (hostVC && [AxsIslandRuntime axs_island_responds:hostVC sel:sel]) {
            [AxsIslandRuntime axs_island_call:hostVC sel:sel arg:@(YES)];
        }
    } @catch (NSException *e) {
        [self axs_island_log:@"host touch sharing exception: %@", e.reason];
    }
}

// 多路径创建实时活动宿主视图，全部运行时探测；失败返回 nil（走自绘兜底卡片）。
- (UIView *)axs_island_hostViewForItem:(id)item descriptor:(id)descriptor bundleID:(NSString *)bundleID
                 viewController:(UIViewController **)outVC {
    // 路径 A：SBActivityViewController initWithActivityItem:sceneType:payloadID:
    @try {
        Class vcCls = NSClassFromString(@"SBActivityViewController");
        if (vcCls) {
            NSInteger sceneType = 0;
            id scene = [AxsIslandRuntime axs_island_call:descriptor sel:@selector(sceneType)];
            if ([scene isKindOfClass:[NSNumber class]]) sceneType = [scene integerValue];

            id vc = [AxsIslandRuntime axs_island_allocInit:@"SBActivityViewController"
                                            initSel:@selector(initWithActivityItem:sceneType:payloadID:)
                                               args:@[item ?: NSNull.null, @(sceneType), NSNull.null]];
            if (vc && [vc respondsToSelector:@selector(view)]) {
                UIView *view = [vc valueForKey:@"view"];
                if ([view isKindOfClass:[UIView class]]) {
                    if (outVC) *outVC = vc;
                    [self axs_island_applyHostTouchSharing:vc];
                    [self axs_island_log:@"host via SBActivityViewController scene=%ld", (long)sceneType];
                    return view;
                }
            }
        }
    } @catch (NSException *e) {
        [self axs_island_log:@"SBActivityViewController host failed: %@", e.reason];
    }

    // 路径 B：ACUISActivityHostViewControllerFactory
    @try {
        Class factoryCls = NSClassFromString(@"ACUISActivityHostViewControllerFactory");
        id factory = nil;
        if (factoryCls) {
            factory = [AxsIslandRuntime axs_island_invokeClass:@"ACUISActivityHostViewControllerFactory"
                                                    sel:@selector(sharedFactory) args:@[]];
            if (!factory) factory = [AxsIslandRuntime axs_island_invokeClass:@"ACUISActivityHostViewControllerFactory"
                                                                   sel:@selector(defaultFactory) args:@[]];
            if (!factory) factory = [[factoryCls alloc] init];
        }
        if (factory) {
            // 构造 metricsRequest（best-effort，不同 iOS 版本签名不同，失败则用无 metrics 版本）。
            id metrics = nil;
            Class metricsCls = NSClassFromString(@"ACUISActivityItemMetricsRequest");
            if (metricsCls) {
                metrics = [[metricsCls alloc] init];
            }
            SEL sel1 = @selector(activityHostViewControllerWithDescriptor:metricsRequest:);
            SEL sel2 = @selector(activityHostViewControllerWithDescriptor:sceneType:metricsRequest:);
            id hostVC = nil;
            if (metrics && [factory respondsToSelector:sel1]) {
                hostVC = [AxsIslandRuntime axs_island_invoke:factory sel:sel1 args:@[descriptor ?: NSNull.null, metrics]];
            } else if ([factory respondsToSelector:sel2]) {
                hostVC = [AxsIslandRuntime axs_island_invoke:factory sel:sel2 args:@[descriptor ?: NSNull.null, @(0), NSNull.null]];
            } else if ([factory respondsToSelector:sel1]) {
                hostVC = [AxsIslandRuntime axs_island_invoke:factory sel:sel1 args:@[descriptor ?: NSNull.null, NSNull.null]];
            }
            if (hostVC && [hostVC respondsToSelector:@selector(view)]) {
                UIView *view = [hostVC valueForKey:@"view"];
                if ([view isKindOfClass:[UIView class]]) {
                    if (outVC) *outVC = hostVC;
                    [self axs_island_applyHostTouchSharing:hostVC];
                    [self axs_island_log:@"host via ACUISActivityHostViewControllerFactory"];
                    return view;
                }
            }
        }
    } @catch (NSException *e) {
        [self axs_island_log:@"ACUIS factory host failed: %@", e.reason];
    }

    [self axs_island_log:@"no host view for %@ — using simple card fallback", bundleID];
    return nil;
}

@end
