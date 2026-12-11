TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = SpringBoard Preferences PosterBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = PanoramaX

PanoramaX_FILES = Tweak/Tweak.xm Tweak/PXPicker.xm Tweak/PXPickerUI.m Tweak/PXStore.m Tweak/PXMotion.m Tweak/PXPanoramaView.m Tweak/PXVisibility.m Tweak/PXDump.m Tweak/PXSettings.m
PanoramaX_FRAMEWORKS = UIKit CoreMotion ImageIO QuartzCore PhotosUI
PanoramaX_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable

SUBPROJECTS += PanoramaXPrefs

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/aggregate.mk
