#import "AxsIslandWindow.h"
#import "AxsIslandIslandView.h"
#import "AxsIslandConfig.h"

@interface AxsIslandRootViewController : UIViewController
// 私有系统方法：允许该 VC 的视图在锁屏界面上显示（对齐原半岛 DSIslandRootViewController）。
- (BOOL)_canShowWhileLocked;
@end

@implementation AxsIslandRootViewController
- (BOOL)prefersStatusBarHidden { return NO; }
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
- (BOOL)_canShowWhileLocked { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}
@end

@interface AxsIslandWindow ()
@property (nonatomic, strong) AxsIslandRootViewController *rootVC;
@property (nonatomic, strong) AxsIslandIslandView *islandView;
@property (nonatomic, assign) BOOL islandVisible;
@property (nonatomic, assign) BOOL islandExpanded;
@property (nonatomic, strong) UITapGestureRecognizer *tapRecognizer;
@property (nonatomic, strong) UISwipeGestureRecognizer *swipeRecognizer;
// 私有系统方法覆盖（运行时存在，编译期无公开头），用于避免抢占 key window / 影响状态栏。
- (BOOL)_canBecomeKeyWindow;
- (BOOL)_canAffectStatusBarAppearance;
@end

@implementation AxsIslandWindow

#pragma mark - Scene / construction

// 选择当前最合适的 UIWindowScene：优先前台激活，其次任意已连接的 window scene。
// 原半岛 DSIslandWindow 同时使用 initWithWindowScene: 与 connectedScenes/activationState，
// 这里对齐该做法，避免无 scene 的 window 在 SpringBoard 布局/显示时触发空指针。
+ (UIWindowScene *)axs_island_preferredWindowScene {
    UIWindowScene *fallback = nil;
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *ws = (UIWindowScene *)scene;
        if (ws.activationState == UISceneActivationStateForegroundActive) {
            return ws;
        }
        if (!fallback) fallback = ws;
    }
    return fallback;
}

+ (instancetype)axs_island_windowWithPreferredScene {
    UIWindowScene *scene = [self axs_island_preferredWindowScene];
    if (scene) {
        return [[self alloc] initWithWindowScene:scene];
    }
    return [[self alloc] initWithFrame:[UIScreen mainScreen].bounds];
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.windowLevel = UIWindowLevelStatusBar + 100;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = YES;
        // 初始隐藏：仅在首次 presentActivity 时置 NO，避免空窗口在激活前进入层级干扰 SpringBoard。
        self.hidden = YES;

        _rootVC = [[AxsIslandRootViewController alloc] init];
        _rootVC.view.backgroundColor = [UIColor clearColor];
        _rootVC.view.userInteractionEnabled = YES;
        self.rootViewController = _rootVC;

        _islandView = [[AxsIslandIslandView alloc] initWithFrame:CGRectZero];
        _islandView.backgroundColor = [UIColor blackColor];
        _islandView.userInteractionEnabled = YES;
        [_rootVC.view addSubview:_islandView];

        _tapRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(axs_island_handleTap:)];
        _tapRecognizer.cancelsTouchesInView = NO;
        [_islandView addGestureRecognizer:_tapRecognizer];

        _swipeRecognizer = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(axs_island_handleSwipe:)];
        _swipeRecognizer.direction = UISwipeGestureRecognizerDirectionUp;
        [_islandView addGestureRecognizer:_swipeRecognizer];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - SpringBoard safety（对齐原半岛 DSIslandWindow）

// 透明悬浮窗绝不成为 key window，避免抢占 SpringBoard 键盘/状态栏焦点。
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)_canBecomeKeyWindow { return NO; }
// 不影响系统状态栏外观（时间/电池/信号等仍由 SpringBoard 管理）。
- (BOOL)_canAffectStatusBarAppearance { return NO; }

#pragma mark - Layout

- (CGFloat)axs_island_topInset {
    // 刘海屏顶部对齐到刘海区域；面板可在后续版本提供校准偏移。
    return 11.0;
}

- (CGRect)axs_island_compactFrame {
    CGFloat defaultW = [[AxsIslandConfig axs_island_shared] axs_island_doubleForKey:@"compactWidth" defaultValue:122.0];
    CGFloat defaultH = [[AxsIslandConfig axs_island_shared] axs_island_doubleForKey:@"compactHeight" defaultValue:37.0];
    CGFloat w = defaultW;
    CGFloat h = defaultH;

    // 有系统活动宿主视图时，紧凑胶囊按内容尺寸自适应（受限在面板默认与上限之间）；
    // 取不到内容尺寸则回退面板默认胶囊尺寸。
    UIView *host = self.islandView.activity.hostedView;
    if (host) {
        CGSize fit = [host systemLayoutSizeFittingSize:UILayoutFittingCompressedSize];
        CGFloat contentW = fit.width;
        CGFloat contentH = fit.height;
        @try {
            id next = [host nextResponder];
            if (next && [next respondsToSelector:@selector(preferredContentSize)]) {
                CGSize pref = [(id)next preferredContentSize];
                contentW = MAX(contentW, pref.width);
                contentH = MAX(contentH, pref.height);
            }
        } @catch (NSException *e) {
            (void)e;
        }
        CGFloat screenW = [UIScreen mainScreen].bounds.size.width;
        if (contentW > 0) w = MIN(screenW - 24.0, MAX(defaultW, contentW));
        if (contentH > 0) h = MIN(48.0, MAX(defaultH, contentH));
    }
    CGFloat screenW = [UIScreen mainScreen].bounds.size.width;
    return CGRectMake((screenW - w) / 2.0, [self axs_island_topInset], w, h);
}

- (CGRect)axs_island_expandedFrameForHeight:(CGFloat)height {
    CGFloat margin = 12.0;
    CGFloat screenW = [UIScreen mainScreen].bounds.size.width;
    CGFloat w = screenW - margin * 2.0;
    return CGRectMake(margin, [self axs_island_topInset], w, height);
}

- (void)axs_island_relayout {
    if (!self.islandVisible) return;
    CGRect target = self.islandExpanded
        ? [self axs_island_expandedFrameForHeight:[self.islandView axs_island_preferredExpandedHeight]]
        : [self axs_island_compactFrame];
    [UIView animateWithDuration:0.25 animations:^{
        self.islandView.frame = target;
    }];
}

#pragma mark - Public

- (void)axs_island_presentActivity:(AxsIslandActivity *)activity expanded:(BOOL)expanded {
    [self.islandView axs_island_configureWithActivity:activity];
    self.islandExpanded = expanded;
    CGRect target = expanded
        ? [self axs_island_expandedFrameForHeight:[self.islandView axs_island_preferredExpandedHeight]]
        : [self axs_island_compactFrame];

    if (!self.islandVisible) {
        self.islandVisible = YES;
        self.hidden = NO;
        CGRect start = [self axs_island_compactFrame];
        self.islandView.frame = start;
        self.islandView.alpha = 0.0;
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            self.islandView.alpha = 1.0;
            self.islandView.frame = target;
            [self.islandView axs_island_setExpanded:expanded animated:NO];
        } completion:nil];
    } else {
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
            self.islandView.frame = target;
            [self.islandView axs_island_setExpanded:expanded animated:NO];
        } completion:nil];
    }
}

- (void)axs_island_dismissAnimated:(BOOL)animated {
    if (!self.islandVisible) return;
    self.islandVisible = NO;
    self.islandExpanded = NO;
    void (^hide)(void) = ^{
        self.islandView.alpha = 0.0;
        self.islandView.frame = [self axs_island_compactFrame];
    };
    if (animated) {
        [UIView animateWithDuration:0.22 animations:hide completion:^(BOOL finished) {
            self.hidden = YES;
            self.islandView.alpha = 1.0;
        }];
    } else {
        hide();
        self.hidden = YES;
        self.islandView.alpha = 1.0;
    }
}

- (void)axs_island_setExpanded:(BOOL)expanded animated:(BOOL)animated {
    if (!self.islandVisible || self.islandExpanded == expanded) return;
    self.islandExpanded = expanded;
    CGRect target = expanded
        ? [self axs_island_expandedFrameForHeight:[self.islandView axs_island_preferredExpandedHeight]]
        : [self axs_island_compactFrame];
    void (^animations)(void) = ^{
        self.islandView.frame = target;
        [self.islandView axs_island_setExpanded:expanded animated:NO];
    };
    if (animated) {
        [UIView animateWithDuration:0.30 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:animations completion:nil];
    } else {
        animations();
    }
}

#pragma mark - Gestures

- (void)axs_island_handleTap:(UITapGestureRecognizer *)recognizer {
    if (self.onTapIsland) self.onTapIsland();
}

- (void)axs_island_handleSwipe:(UISwipeGestureRecognizer *)recognizer {
    if (self.onSwipeUp) self.onSwipeUp();
}

#pragma mark - Touch passthrough

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (self.hidden || !self.islandVisible) return nil;
    CGPoint p = [self convertPoint:point toView:self.islandView];
    if ([self.islandView pointInside:p withEvent:event]) {
        return [self.islandView hitTest:p withEvent:event];
    }
    return nil;
}

@end
