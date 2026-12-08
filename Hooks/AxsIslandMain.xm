// =============================================================================
//  AxsIslandMain.xm — 灵动半岛（SpringBoard 注入，rootless / roothide）
//
//  分层：
//    AxsIslandManager      活动调度、Darwin 通知、系统状态、生物识别、实时活动
//    AxsIslandWindow       透明全屏窗口 + 岛体触摸透传 + 展开动画
//    AxsIslandIslandView   黑色胶囊 / 展开卡片 / Live Activity 宿主容器
//    AxsIslandRuntime      私有类与方法的运行时安全探测调用
//    AxsIslandConfig       配置快照（面板为唯一写入方）
//
//  安全边界：不使用 Logos %hook 私有类；所有 SpringBoard 私有接口均在运行时
//  NSClassFromString + respondsToSelector 探测后调用，缺失时静默降级并写日志。
// =============================================================================

#import <UIKit/UIKit.h>
#import "AxsIslandManager.h"

%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application {
    %orig;
    [[AxsIslandManager axs_island_shared] axs_island_install];
}

%end

%ctor {
    @autoreleasepool {
        [[AxsIslandManager axs_island_shared] axs_island_install];
    }
}
