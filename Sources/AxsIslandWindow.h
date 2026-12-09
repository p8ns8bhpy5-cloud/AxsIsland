#pragma once

#import <UIKit/UIKit.h>
#import "AxsIslandActivity.h"

@class AxsIslandIslandView;

// 承载灵动岛的透明全屏窗口。只有岛本体接收触摸，其余区域透传给系统。
@interface AxsIslandWindow : UIWindow

@property (nonatomic, strong, readonly) AxsIslandIslandView *islandView;
@property (nonatomic, assign, readonly) BOOL islandVisible;
@property (nonatomic, assign, readonly) BOOL islandExpanded;

// 点击岛体（用于展开/收起切换）。
@property (nonatomic, copy) void (^onTapIsland)(void);
// 上滑收起。
@property (nonatomic, copy) void (^onSwipeUp)(void);

// 优先关联当前前台 UIWindowScene 构造窗口，找不到 scene 时回退 initWithFrame:。
+ (instancetype)axs_island_windowWithPreferredScene;

- (instancetype)initWithFrame:(CGRect)frame;

- (void)axs_island_presentActivity:(AxsIslandActivity *)activity expanded:(BOOL)expanded;
- (void)axs_island_dismissAnimated:(BOOL)animated;
- (void)axs_island_setExpanded:(BOOL)expanded animated:(BOOL)animated;
- (void)axs_island_relayout;

@end
