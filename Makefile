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
AxsIsland_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += AxsIslandPrefs
include $(THEOS_MAKE_PATH)/aggregate.mk
