#pragma once

#import <UIKit/UIKit.h>

// 本插件不声明任何私有类的编译期接口：所有 SpringBoard 私有类
// （SBActivityManager / SBUIBiometricResource / SBRingerControl /
//  BluetoothManager / SBWiFiManager / SBOrientationLockManager /
//  DNDStateService / SBLockScreenManager / LSApplicationProxy 等）
// 均通过 AxsIslandRuntime 在运行时 NSClassFromString + respondsToSelector
// 探测后调用，避免因 iOS 版本差异导致编译失败或运行时崩溃。
