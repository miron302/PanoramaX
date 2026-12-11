TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = PanoramaXPrefs

PanoramaXPrefs_FILES = RootListController.m
PanoramaXPrefs_FRAMEWORKS = UIKit
# The SDK has no Preferences.framework to link; Settings already has it loaded, so resolve its classes at load time.
PanoramaXPrefs_LDFLAGS = -undefined dynamic_lookup
PanoramaXPrefs_INSTALL_PATH = /Library/PreferenceBundles
PanoramaXPrefs_CFLAGS = -fobjc-arc -I../Tweak

include $(THEOS_MAKE_PATH)/bundle.mk
