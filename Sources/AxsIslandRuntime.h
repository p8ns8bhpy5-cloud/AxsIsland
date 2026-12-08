#pragma once

#import <Foundation/Foundation.h>

// 运行时私有接口安全调用层。
// 所有 SpringBoard 私有类（SBActivityManager / SBUIBiometricResource /
// SBRingerControl / BluetoothManager / SBWiFiManager 等）都通过
// NSClassFromString 动态获取，调用前检查 respondsToSelector，
// 不存在的类或方法只会返回 nil/NO，不会导致安全模式。
@interface AxsIslandRuntime : NSObject

+ (Class)axs_island_classNamed:(NSString *)name;
+ (BOOL)axs_island_classExists:(NSString *)name;

// 依次尝试常见单例 selector，返回第一个可用的单例。
+ (id)axs_island_sharedInstance:(NSString *)className;

+ (BOOL)axs_island_responds:(id)obj sel:(SEL)sel;

+ (id)axs_island_call:(id)obj sel:(SEL)sel;
+ (id)axs_island_call:(id)obj sel:(SEL)sel arg:(id)arg;
+ (id)axs_island_call:(id)obj sel:(SEL)sel arg1:(id)arg1 arg2:(id)arg2;

+ (BOOL)axs_island_bool:(id)obj sel:(SEL)sel;
+ (NSInteger)axs_island_integer:(id)obj sel:(SEL)sel;
+ (double)axs_island_double:(id)obj sel:(SEL)sel;

// 通用调用：对象参数直接传，基本类型传 NSNumber，SEL 传 NSString。
+ (id)axs_island_invoke:(id)obj sel:(SEL)sel args:(NSArray *)args;
+ (id)axs_island_invokeClass:(NSString *)className sel:(SEL)sel args:(NSArray *)args;

// alloc + init（init 返回 +1，由 ARC 接管）。
+ (id)axs_island_allocInit:(NSString *)className initSel:(SEL)initSel args:(NSArray *)args;

@end
