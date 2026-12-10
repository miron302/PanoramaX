TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = PanoramaXPrefs

PanoramaXPrefs_FILES = RootListController.m ../Tweak/PXSettings.m
PanoramaXPrefs_FRAMEWORKS = UIKit
PanoramaXPrefs_PRIVATE_FRAMEWORKS = Preferences
PanoramaXPrefs_INSTALL_PATH = /Library/PreferenceBundles
PanoramaXPrefs_CFLAGS = -fobjc-arc -I../Tweak

include $(THEOS_MAKE_PATH)/bundle.mk
