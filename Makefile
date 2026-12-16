export THEOS_PACKAGE_SCHEME = rootless
export TARGET = iphone:clang:latest:15.0
export ARCHS = arm64

THEOS_PACKAGE_COMPRESSION = gzip
_THEOS_PLATFORM_DPKG_DEB_COMPRESSION = gzip
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = PadIsland

PadIsland_FILES = \
	src/Tweak.x \
	src/PIPreferences.m \
	src/PIImageColorExtractor.m \
	src/PIMediaController.m \
	src/PIAppCleaner.m \
	src/PISystemMonitor.m \
	src/PIAudioWaveView.m \
	src/PIIslandView.m \
	src/PIIslandWindow.m \
	src/PIIslandManager.m

PadIsland_CFLAGS = -fobjc-arc -Isrc -Wno-deprecated-declarations
PadIsland_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += PadIslandPrefs
include $(THEOS_MAKE_PATH)/aggregate.mk
