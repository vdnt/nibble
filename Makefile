APP      := Nibble
BUILD    := build
BUNDLE   := $(BUILD)/$(APP).app
BINARY   := $(BUNDLE)/Contents/MacOS/$(APP)
SOURCES  := $(wildcard Sources/*.swift)

.PHONY: all app run install clean

all: app

app: $(BINARY)

$(BUILD)/AppIcon.icns: tools/makeicon.swift
	mkdir -p $(BUILD)
	swift tools/makeicon.swift $(BUILD)/AppIcon.iconset
	iconutil -c icns $(BUILD)/AppIcon.iconset -o $(BUILD)/AppIcon.icns

$(BINARY): $(SOURCES) Resources/Info.plist $(BUILD)/AppIcon.icns
	mkdir -p $(BUNDLE)/Contents/MacOS $(BUNDLE)/Contents/Resources
	cp Resources/Info.plist $(BUNDLE)/Contents/Info.plist
	cp $(BUILD)/AppIcon.icns $(BUNDLE)/Contents/Resources/AppIcon.icns
	swiftc -O $(SOURCES) -o $(BINARY) \
		-framework AppKit -framework ServiceManagement
	codesign --force --sign - $(BUNDLE)

run: app
	open $(BUNDLE)

install: app
	rm -rf /Applications/$(APP).app
	cp -R $(BUNDLE) /Applications/
	@echo "Installed to /Applications/$(APP).app"

clean:
	rm -rf $(BUILD)
