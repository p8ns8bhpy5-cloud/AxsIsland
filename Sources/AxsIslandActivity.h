#pragma once

#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, AxsIslandActivityKind) {
    AxsIslandActivityKindGeneric = 0,
    AxsIslandActivityKindCharging,
    AxsIslandActivityKindLowBattery,
    AxsIslandActivityKindRinger,
    AxsIslandActivityKindBluetooth,
    AxsIslandActivityKindWifi,
    AxsIslandActivityKindAirplane,
    AxsIslandActivityKindFocus,
    AxsIslandActivityKindScreenshot,
    AxsIslandActivityKindRotation,
    AxsIslandActivityKindUnlock,
    AxsIslandActivityKindBiometric,
    AxsIslandActivityKindLiveActivity,
};

// 一次上岛的活动。持续型（充电/静音/导航等）由 identifier 管理，
// 状态结束时调用 endActivityWithIdentifier:；瞬时型按 duration 自动收起。
@interface AxsIslandActivity : NSObject

@property (nonatomic, assign) AxsIslandActivityKind kind;
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
// 紧凑胶囊优先展示的短文本（对齐样本 DSActivity.shortText）：导航转向/下一条提示等。
@property (nonatomic, copy) NSString *shortText;
@property (nonatomic, strong) UIImage *icon;
// 活动封面/专辑图（对齐样本 DSActivity.artwork），音乐等场景使用。
@property (nonatomic, strong) UIImage *artwork;
@property (nonatomic, strong) UIColor *tintColor;

// Live Activity 宿主视图（App 自己的实时活动视图），存在时优先嵌入展示。
@property (nonatomic, strong) UIView *hostedView;
// 宿主内容在紧凑态下的适配尺寸（对齐样本 DSActivity.hostedContentSize）。
@property (nonatomic, assign) CGSize hostedContentSize;

// 持续型：状态结束前不自动隐藏；瞬时型：duration 秒后自动收起。
@property (nonatomic, assign) BOOL persistent;
@property (nonatomic, assign) NSTimeInterval duration;

// 导航等重要活动默认展开并保持更久。
@property (nonatomic, assign) BOOL preferExpanded;

+ (instancetype)axs_island_activityWithKind:(AxsIslandActivityKind)kind
                      identifier:(NSString *)identifier
                           title:(NSString *)title
                        subtitle:(NSString *)subtitle
                            icon:(UIImage *)icon;

@end
