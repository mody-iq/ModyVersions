TARGET := iphone:clang:latest:16.0
ARCHS = arm64 arm64e
THEOS_PACKAGE_SCHEME = roothide

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = ModyVersions

ModyVersions_FILES = $(wildcard Sources/*.m)
ModyVersions_FRAMEWORKS = UIKit Foundation Security
ModyVersions_CFLAGS = -fobjc-arc
ModyVersions_CODESIGN_FLAGS = -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
