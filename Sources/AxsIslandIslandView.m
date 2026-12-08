#import "AxsIslandIslandView.h"
#import "AxsIslandConfig.h"

@interface AxsIslandIslandView ()
@property (nonatomic, strong) UIImageView *iconImageView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIView *hostedContainer;
@property (nonatomic, weak) UIView *currentHostedView;
@end

@implementation AxsIslandIslandView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor blackColor];
        self.clipsToBounds = YES;
        self.layer.masksToBounds = YES;

        _iconImageView = [[UIImageView alloc] init];
        _iconImageView.contentMode = UIViewContentModeScaleAspectFit;
        _iconImageView.tintColor = [UIColor whiteColor];
        [self addSubview:_iconImageView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightSemibold];
        _titleLabel.numberOfLines = 1;
        _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.textColor = [UIColor colorWithWhite:1.0 alpha:0.62];
        _subtitleLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightRegular];
        _subtitleLabel.numberOfLines = 1;
        _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [self addSubview:_subtitleLabel];

        _hostedContainer = [[UIView alloc] init];
        _hostedContainer.backgroundColor = [UIColor clearColor];
        _hostedContainer.clipsToBounds = YES;
        _hostedContainer.hidden = YES;
        [self addSubview:_hostedContainer];
    }
    return self;
}

- (void)axs_island_configureWithActivity:(AxsIslandActivity *)activity {
    _activity = activity;

    UIImage *icon = activity.icon;
    if (!icon && activity.kind == AxsIslandActivityKindBiometric) {
        icon = [UIImage systemImageNamed:@"faceid"];
    }
    self.iconImageView.image = [icon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    self.iconImageView.tintColor = activity.tintColor ?: [UIColor whiteColor];

    self.titleLabel.text = activity.title;
    self.subtitleLabel.text = activity.subtitle;

    // 切换宿主视图
    if (self.currentHostedView && self.currentHostedView.superview == self.hostedContainer) {
        [self.currentHostedView removeFromSuperview];
    }
    self.currentHostedView = nil;
    if (activity.hostedView) {
        activity.hostedView.frame = self.hostedContainer.bounds;
        activity.hostedView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self.hostedContainer addSubview:activity.hostedView];
        self.currentHostedView = activity.hostedView;
    }
    [self setNeedsLayout];
}

- (CGFloat)axs_island_preferredExpandedHeight {
    if (self.activity.kind == AxsIslandActivityKindBiometric) {
        // 修复点：Face ID / Touch ID 提示使用紧凑高度，不再有 136pt 留白。
        return 52.0;
    }
    if (self.activity.hostedView) {
        return 96.0;
    }
    double configured = [[AxsIslandConfig axs_island_shared] axs_island_doubleForKey:@"expandedHeight" defaultValue:76.0];
    return MAX(56.0, configured);
}

- (void)axs_island_setExpanded:(BOOL)expanded animated:(BOOL)animated {
    if (_expanded == expanded) return;
    _expanded = expanded;
    void (^changes)(void) = ^{
        [self setNeedsLayout];
        [self layoutIfNeeded];
    };
    if (animated) {
        double speed = [[AxsIslandConfig axs_island_shared] axs_island_doubleForKey:@"animationSpeed" defaultValue:1.0];
        speed = MAX(0.5, MIN(2.0, speed));
        [UIView animateWithDuration:0.30 / speed delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:changes completion:nil];
    } else {
        changes();
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    BOOL hostMode = self.expanded && self.activity.hostedView != nil;

    if (hostMode) {
        self.hostedContainer.hidden = NO;
        self.hostedContainer.frame = self.bounds;
        self.iconImageView.hidden = YES;
        self.titleLabel.hidden = YES;
        self.subtitleLabel.hidden = YES;
        if (self.currentHostedView) {
            self.currentHostedView.frame = self.hostedContainer.bounds;
        }
    } else {
        self.hostedContainer.hidden = YES;
        self.iconImageView.hidden = NO;
        self.titleLabel.hidden = !self.expanded;
        self.subtitleLabel.hidden = !self.expanded;

        BOOL biometric = self.activity.kind == AxsIslandActivityKindBiometric;
        if (self.expanded) {
            CGFloat iconSize = biometric ? 24.0 : 30.0;
            CGFloat left = biometric ? 14.0 : 16.0;
            self.iconImageView.frame = CGRectMake(left, (h - iconSize) / 2.0, iconSize, iconSize);
            CGFloat textX = left + iconSize + 10.0;
            CGFloat textW = MAX(0, w - textX - 14.0);
            self.titleLabel.frame = CGRectMake(textX, h / 2.0 - 17.0, textW, 18.0);
            self.subtitleLabel.frame = CGRectMake(textX, h / 2.0 + 2.0, textW, 14.0);
            self.titleLabel.alpha = 1.0;
            self.subtitleLabel.alpha = 1.0;
        } else {
            CGFloat iconSize = MIN(24.0, h - 12.0);
            self.iconImageView.frame = CGRectMake((w - iconSize) / 2.0, (h - iconSize) / 2.0, iconSize, iconSize);
            self.titleLabel.frame = CGRectZero;
            self.subtitleLabel.frame = CGRectZero;
        }
    }

    double radius = [[AxsIslandConfig axs_island_shared] axs_island_doubleForKey:@"cornerRadius" defaultValue:0.0];
    if (radius <= 0.0) {
        radius = self.expanded ? MIN(24.0, h / 2.0) : h / 2.0;
    }
    // 关闭 layer 隐式动画，让圆角随 frame 动画逐帧更新。
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.layer.cornerRadius = radius;
    [CATransaction commit];
}

@end
