APP := build/Playtime.app
FLAGS := -fobjc-arc -Wall -Wextra -Werror -O2 -mmacosx-version-min=14.4 -fstack-protector-strong
FRAMEWORKS := -framework Cocoa -framework ApplicationServices -framework Security -framework ServiceManagement
SIGN_IDENTITY ?= -
SUPPORT := Sources/BrowserStatus.m Sources/Settings.m

.PHONY: all test check
all: $(APP)/Contents/_CodeSignature/CodeResources

build/Playtime.icns: Artwork/DrawIcon.m Makefile
	mkdir -p build/Playtime.iconset
	$(CC) $(FLAGS) -framework Cocoa $< -o build/draw
	build/draw build/Playtime.iconset
	/usr/bin/iconutil -c icns build/Playtime.iconset -o $@

$(APP)/Contents/_CodeSignature/CodeResources: Sources/main.m $(SUPPORT) $(SUPPORT:.m=.h) Sources/Info.plist Sources/Playtime.entitlements build/Playtime.icns Makefile
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp Sources/Info.plist $(APP)/Contents/
	cp build/Playtime.icns $(APP)/Contents/Resources/
	$(CC) $(FLAGS) $(FRAMEWORKS) Sources/main.m $(SUPPORT) -o $(APP)/Contents/MacOS/Playtime
	/usr/bin/codesign --force --sign "$(SIGN_IDENTITY)" --options runtime --entitlements Sources/Playtime.entitlements $(APP)
	/usr/bin/codesign --verify --strict $(APP)

test: all
	$(CC) $(FLAGS) $(FRAMEWORKS) Tests/BrowserStatus.m Sources/BrowserStatus.m -o build/test-browser
	build/test-browser
	$(CC) $(FLAGS) $(FRAMEWORKS) Tests/MediaKeys.m $(SUPPORT) -o build/test
	@set -eu; work=$$(mktemp -d); trap 'rm -rf "$$work"' EXIT; \
	  testBin="$$PWD/build/test"; cd "$$work"; "$$testBin"

check: test
	$(CC) $(FLAGS) $(FRAMEWORKS) Tests/Settings.m $(SUPPORT) -o build/test-settings
	build/test-settings --managed-login
	$(CC) $(FLAGS) --analyze -Xanalyzer -analyzer-output=text Sources/main.m $(SUPPORT) Artwork/DrawIcon.m
