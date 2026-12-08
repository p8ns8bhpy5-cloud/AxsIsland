#pragma once

#import <Foundation/Foundation.h>

// 配置键约定（面板与 Tweak 共用同一套键名，默认值只在消费端兜底，Tweak 不写盘）
//
// enabled            BOOL    启用插件（默认 NO，安装后到设置里打开）
// compactWidth       real    紧凑胶囊宽度 pt（默认 126）
// compactHeight      real    紧凑胶囊高度 pt（默认 37）
// expandedHeight     real    展开卡片高度 pt（默认 76）
// cornerRadius       real    圆角 pt，0 表示自动（紧凑=高度/2，展开=24）
// animationSpeed     real    动画速度倍率 0.5~2.0（默认 1.0，越大越快）
// actCharging        BOOL    充电上岛（默认 YES）
// actLowBattery      BOOL    低电量 / 低电量模式（默认 YES）
// actRinger          BOOL    静音 / 铃声（默认 YES）
// actBluetooth       BOOL    蓝牙（默认 YES）
// actWifi            BOOL    Wi-Fi（默认 YES）
// actAirplane        BOOL    飞行模式（默认 YES）
// actFocus           BOOL    专注模式（默认 YES）
// actScreenshot      BOOL    截图（默认 YES）
// actRotation        BOOL    旋转锁定（默认 YES）
// actUnlock          BOOL    解锁提示（默认 YES）
// actBiometrics      BOOL    Face ID / Touch ID 紧凑提示（默认 YES，修复“太大”）
// liveActivities     BOOL    全局实时活动 / 导航上岛（默认 YES，修复“导航不上岛”）
// liveMinimized      BOOL    实时活动最小化视图（默认 YES）
// liveNavigationBoost BOOL  导航活动优先并保持展开（默认 YES）
// diagnostics        BOOL    诊断日志（默认 YES，便于真机反馈定位）

@interface AxsIslandConfig : NSObject

+ (instancetype)axs_island_shared;

- (BOOL)axs_island_isEnabled;
- (id)axs_island_valueForKey:(NSString *)key defaultValue:(id)defaultValue;
- (BOOL)axs_island_boolForKey:(NSString *)key defaultValue:(BOOL)defaultValue;
- (double)axs_island_doubleForKey:(NSString *)key defaultValue:(double)defaultValue;
- (NSInteger)axs_island_integerForKey:(NSString *)key defaultValue:(NSInteger)defaultValue;
- (NSString *)axs_island_stringForKey:(NSString *)key defaultValue:(NSString *)defaultValue;

- (void)axs_island_reload;

@end
