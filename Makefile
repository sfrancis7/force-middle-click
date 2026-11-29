APP_NAME   := ForceMiddleClick
BUILD_DIR  := build
APP        := $(BUILD_DIR)/$(APP_NAME).app
VERSION    := $(shell /usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)

# Signing identity. Defaults to the local self-signed "ForceMiddleClick Local" certificate if
# present (keeps Accessibility permission across rebuilds), otherwise ad-hoc. For distribution,
# set SIGN_IDENTITY="Developer ID Application: …".
SIGN_IDENTITY ?= $(shell security find-identity -p codesigning | awk '/"ForceMiddleClick Local"/ {print $$2; exit}')
SIGN_IDENTITY := $(if $(SIGN_IDENTITY),$(SIGN_IDENTITY),-)
# Keychain profile created with `xcrun notarytool store-credentials`.
NOTARY_PROFILE ?= forcemiddleclick

.PHONY: all build app test install run release notarize icon clean

all: app

build:
	swift build -c release

test:
	swift test

app: build
	rm -rf "$(APP)"
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"
	cp "$$(swift build -c release --show-bin-path)/$(APP_NAME)" "$(APP)/Contents/MacOS/"
	cp Resources/Info.plist "$(APP)/Contents/"
	cp Resources/AppIcon.icns "$(APP)/Contents/Resources/"
	codesign --force --options runtime --timestamp=none --sign "$(SIGN_IDENTITY)" "$(APP)"
	@echo "Built $(APP) $(VERSION)"

install: app
	-pkill -x $(APP_NAME)
	rm -rf "/Applications/$(APP_NAME).app"
	cp -R "$(APP)" /Applications/
	open "/Applications/$(APP_NAME).app"

run: app
	-pkill -x $(APP_NAME)
	open "$(APP)"

# Zip for distribution. With a Developer ID identity, run `make notarize` afterwards.
release: test app
	ditto -c -k --keepParent "$(APP)" "$(BUILD_DIR)/$(APP_NAME)-$(VERSION).zip"
	@echo "Packaged $(BUILD_DIR)/$(APP_NAME)-$(VERSION).zip"

notarize:
	xcrun notarytool submit "$(BUILD_DIR)/$(APP_NAME)-$(VERSION).zip" --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple "$(APP)"
	ditto -c -k --keepParent "$(APP)" "$(BUILD_DIR)/$(APP_NAME)-$(VERSION).zip"

icon:
	swift scripts/make-icon.swift Resources/AppIcon.icns

clean:
	rm -rf .build "$(BUILD_DIR)"
