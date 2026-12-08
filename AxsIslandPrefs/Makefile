include ../AxsIslandBuild.mk
include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = AxsIslandPrefs
AxsIslandPrefs_FILES = $(wildcard *.m)
AxsIslandPrefs_CFLAGS = -fobjc-arc -I../Sources
AxsIslandPrefs_FRAMEWORKS = UIKit Foundation CoreFoundation
AxsIslandPrefs_PRIVATE_FRAMEWORKS = Preferences
AxsIslandPrefs_INSTALL_PATH = /Library/PreferenceBundles

include $(THEOS_MAKE_PATH)/bundle.mk
