#pragma once

#import <UIKit/UIKit.h>
#import "AxsIslandActivity.h"

// 灵动岛本体：黑色圆角胶囊。紧凑态只显示小图标；展开态显示
// 图标 + 标题/副标题，或直接嵌入 Live Activity 宿主视图。
// 生物识别等提示使用紧凑尺寸，避免原插件“图标/留白过大”的问题。
@interface AxsIslandIslandView : UIView

@property (nonatomic, strong, readonly) AxsIslandActivity *activity;
@property (nonatomic, assign, readonly) BOOL expanded;

- (void)axs_island_configureWithActivity:(AxsIslandActivity *)activity;
- (void)axs_island_setExpanded:(BOOL)expanded animated:(BOOL)animated;

// 展开态内容高度（由活动类型决定，生物识别更矮）。
- (CGFloat)axs_island_preferredExpandedHeight;

@end
