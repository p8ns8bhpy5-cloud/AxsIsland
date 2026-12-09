DEBUG = 0
FINALPACKAGE = 1

ARCHS = arm64 arm64e

# Share the SDK and deployment targets with the PreferenceBundle.
include AxsIslandBuild.mk
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = AxsIsland
AxsIsland_FILES = $(wildcard Hooks/*.xm Sources/*.m)
AxsIsland_CFLAGS = -fobjc-arc -I./Headers -I./Sources
AxsIsland_FRAMEWORKS = UIKit Foundation CoreFoundation CoreGraphics QuartzCore
# 本插件不使用 %hook / MSHookMessageEx 等 Substrate 方法替换（全部走运行时
# NSInvocation + %ctor 启动），因此不链接 CydiaSubstrate。NathanLR + ElleKit 环境的
# SpringBoard 进程内没有 CydiaSubstrate.framework（崩溃日志 usedImages 实证只有
# libellekit.dylib），保留该强依赖会让 dyld 因找不到库而在映射阶段直接拒绝加载整个
# dylib（表现为插件完全不出现、无任何日志）。移除后仅依赖系统框架；ElleKit 仍按
# TweakInject 下的同名 plist filter 正常注入。若未来重新引入 %hook，再恢复本行：
# AxsIsland_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += AxsIslandPrefs
include $(THEOS_MAKE_PATH)/aggregate.mk
