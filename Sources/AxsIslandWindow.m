#import "AxsIslandWindow.h"
#import "AxsIslandIslandView.h"
#import "AxsIslandConfig.h"

@interface AxsIslandRootViewController : UIViewController
@end

@implementation AxsIslandRootViewController
- (BOOL)prefersStatusBarHidden { return NO; }
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
@end

@interface AxsIslandWindow ()
@property (nonatomic, strong) AxsIslandRootViewController *rootVC;
@property (nonatomic, strong) AxsIslandIslandView *islandView;
@property (nonatomic, assign) BOOL islandVisible;
@property (nonatomic, assign) BOOL islandExpanded;
@property (nonatomic, strong) UITapGestureRecognizer *tapRecognizer;
@property (nonatomic, strong) UISwipeGestureRecognizer *swipeRecognizer;
@end

@implementation AxsIslandWindow

- (instancetype)axs_island_init {
    CGRect bounds = [UIScreen mainScreen].bounds;
    self = [super initWithFrame:bounds];
    if (self) {
        self.windowLevel = UIWindowLevelStatusBar + 100;
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = YES;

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

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(axs_island_relayout)
                                                     name:UIApplicationDidChangeStatusBarOrientationNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Layout

- (CGFloat)axs_island_topInset {
    // 刘海屏顶部对齐到刘海区域；面板可在后续版本提供校准偏移。
    return 11.0;
}

- (CGRect)axs_island_compactFrame {
    CGFloat w = [[AxsIslandConfig axs_island_shared] axs_island_doubleForKey:@"compactWidth" defaultValue:122.0];
    CGFloat h = [[AxsIslandConfig axs_island_shared] axs_island_doubleForKey:@"compactHeight" defaultValue:37.0];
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
