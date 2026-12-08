#pragma once

#import <Foundation/Foundation.h>

// 灵动半岛核心管理器：
//  - 安装透明岛窗口并调度活动（通知 / 状态 / 解锁 / 生物识别 / 实时活动）
//  - 所有 SpringBoard 私有类均运行时探测，缺失时静默降级并写诊断日志
@interface AxsIslandManager : NSObject

+ (instancetype)axs_island_shared;

// 在 SpringBoard 主线程调用一次（可重复调用，内部 dispatch_once）。
- (void)axs_island_install;

@end
