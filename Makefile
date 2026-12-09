TARGET = iphone:clang:latest:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = OneTweak
OneTweak_FILES = Tweak.m OneCore.m
OneTweak_FRAMEWORKS = UIKit Foundation
OneTweak_CFLAGS = -fobjc-arc -Wno-unused-variable
OneTweak_INSTALL_PATH = /Library/MobileSubstrate/DynamicLibraries

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 One || true"
