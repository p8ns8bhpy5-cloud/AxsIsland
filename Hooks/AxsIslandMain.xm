// =============================================================================
//  AxsIslandMain.xm — 灵动半岛（SpringBoard 注入，rootless / roothide）
//
//  启动策略（为避免安全模式而刻意保守）：
//    1. 不 %hook 任何 SpringBoard 方法，dylib 加载阶段不做方法替换，最小化加载期风险。
//    2. %ctor 仅登记一次延迟引导（内部再延迟 2s，等 SpringBoard 与私有服务稳定）。
//    3. 引导全程 @try 保护；默认关闭时只注册配置变更通知，不创建窗口、不碰私有服务。
//
//  分层：
//    AxsIslandManager      活动调度、Darwin 通知、系统状态、生物识别、实时活动
//    AxsIslandWindow       透明全屏窗口 + 岛体触摸透传 + 展开动画
//    AxsIslandIslandView  黑色胶囊 / 展开卡片 / Live Activity 宿主容器
//    AxsIslandRuntime     私有类与方法的运行时安全探测调用
//    AxsIslandConfig      配置快照（面板为唯一写入方）
// =============================================================================

#import <UIKit/UIKit.h>
#import "AxsIslandManager.h"
#import "AxsIslandPaths.h"

%ctor {
    @autoreleasepool {
        // 最早的注入心跳：只要 dylib 被 ElleKit 加载，就会留下这一行，
        // 与后续是否激活/崩溃无关。Filza 查看 com.axs.island.trace.log 即可确认。
        @try {
            axs_island_trace(@"ctor-load dylib injected");
        } @catch (NSException *e) {
            (void)e;
        }
        @try {
            [[AxsIslandManager axs_island_shared] axs_island_install];
        } @catch (NSException *e) {
            NSLog(@"[AxsIsland] load exception: %@ %@", e.name, e.reason);
            @try {
                axs_island_trace([NSString stringWithFormat:@"ctor-exception %@ %@", e.name, e.reason]);
            } @catch (NSException *e2) {
                (void)e2;
            }
        }
    }
}
