PROJECT := Yapper.xcodeproj
SCHEME := Yapper
DESTINATION := platform=macOS,arch=arm64
DERIVED_DATA := $(HOME)/Library/Developer/Xcode/DerivedData/Yapper-scaffold
APP := $(DERIVED_DATA)/Build/Products/Debug/Yapper.app
# Tests build unsigned (CODE_SIGNING_ALLOWED=NO). Keep them out of DERIVED_DATA so they never replace the
# signed app that macOS privacy permissions (Accessibility, Input Monitoring, Microphone) are granted to.
TEST_DERIVED_DATA := $(DERIVED_DATA)-tests
# The hosted test copy also gets bundle id com.joshhatchard.Yapper.tests (YAPPER_BUNDLE_ID_SUFFIX, app target
# only), so TCC never sees it as the real app. Otherwise both builds share one id and permissions flip.
TEST_BUNDLE_ID_SUFFIX := .tests

BUNDLE_ID := com.joshhatchard.Yapper

.PHONY: help build run stop reset-permissions test dmg lint clean
.DEFAULT_GOAL := help

help:
	@printf '%s\n' 'make run    Build Debug, stop any running Yapper, launch the fresh build' \
		'make stop   Quit Yapper (graceful, then kill); fine when nothing is running' \
		'make reset-permissions  Only for stuck permissions: stop Yapper and reset its privacy grants' \
		'make build  Build Debug only' \
		'make test   Run the test suite (leaves no test host running)' \
		'make dmg    Build a Release Yapper.app and package dist/Yapper-<version>.dmg' \
		'make lint   Run strict Swift formatting lint' \
		'make clean  Clean Xcode build products'

build:
	xcodebuild -quiet -project $(PROJECT) -scheme $(SCHEME) -destination '$(DESTINATION)' -derivedDataPath '$(DERIVED_DATA)' build

# Build first so a failed build never kills a working app, then replace any old copy (even a stale or
# suspended one) and open the fresh signed build.
run:
	$(MAKE) build
	$(MAKE) stop
	open '$(APP)'

# Graceful quit, then SIGTERM, then SIGKILL. SIGCONT first because a suspended (Ctrl-Z) process
# cannot act on a quit request or SIGTERM. Exits 0 when nothing is running.
stop:
	@pgrep -x Yapper >/dev/null 2>&1 || exit 0; \
	pkill -CONT -x Yapper 2>/dev/null; \
	osascript -e 'with timeout of 3 seconds' -e 'tell application id "$(BUNDLE_ID)" to quit' -e 'end timeout' >/dev/null 2>&1; \
	for i in 1 2 3 4 5 6; do pgrep -x Yapper >/dev/null 2>&1 || break; sleep 0.5; done; \
	if pgrep -x Yapper >/dev/null 2>&1; then \
		pkill -CONT -x Yapper 2>/dev/null; pkill -x Yapper 2>/dev/null; \
		for i in 1 2 3 4 5 6; do pgrep -x Yapper >/dev/null 2>&1 || break; sleep 0.5; done; \
	fi; \
	if pgrep -x Yapper >/dev/null 2>&1; then pkill -9 -x Yapper 2>/dev/null; sleep 1; fi; \
	if pgrep -x Yapper >/dev/null 2>&1; then \
		printf '%s\n' 'Could not stop Yapper.' >&2; exit 1; \
	fi

# Only for when permissions get stuck (granted in System Settings but Yapper still shows them off).
reset-permissions:
	$(MAKE) stop
	tccutil reset All $(BUNDLE_ID)
	@printf '%s\n' 'Permissions reset. Relaunch with make run and grant them again.'

# The hosted test copy can outlive xcodebuild, so kill any test host under TEST_DERIVED_DATA afterwards.
# Then unregister the copy from LaunchServices and delete the whole folder, so it never shows up in
# Spotlight/Launchpad as a duplicate Yapper. The exit status is always xcodebuild's.
LSREGISTER := /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
TEST_APP := $(TEST_DERIVED_DATA)/Build/Products/Debug/Yapper.app

test:
	@xcodebuild -quiet -project $(PROJECT) -scheme $(SCHEME) -destination '$(DESTINATION)' -derivedDataPath '$(TEST_DERIVED_DATA)' test CODE_SIGNING_ALLOWED=NO YAPPER_BUNDLE_ID_SUFFIX='$(TEST_BUNDLE_ID_SUFFIX)'; \
	status=$$?; \
	pkill -f '^$(TEST_DERIVED_DATA)/.*/Yapper' 2>/dev/null; \
	if [ -d '$(TEST_APP)' ]; then '$(LSREGISTER)' -u '$(TEST_APP)' >/dev/null 2>&1; fi; \
	rm -rf '$(TEST_DERIVED_DATA)'; \
	exit $$status

# Release build + drag-to-Applications dmg in dist/. See scripts/make-dmg.sh and README > Building a release.
dmg:
	scripts/make-dmg.sh

lint:
	xcrun swift format lint --strict --recursive Yapper YapperTests

clean:
	xcodebuild -quiet -project $(PROJECT) -scheme $(SCHEME) -derivedDataPath '$(DERIVED_DATA)' clean
