TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = MTXX

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = MTXXUnlock

MTXXUnlock_FILES = Tweak.x
MTXXUnlock_CFLAGS = -fobjc-arc
MTXXUnlock_FRAMEWORKS = Foundation

include $(THEOS_MAKE_PATH)/tweak.mk
