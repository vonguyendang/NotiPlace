all: build

build:
	@mkdir -p NotiPlace.app/Contents/MacOS
	@mkdir -p NotiPlace.app/Contents/Resources
	@cp src/Info.plist NotiPlace.app/Contents/
	@cp src/assets/app-icon/icon.icns NotiPlace.app/Contents/Resources/
	@cp src/assets/menu-bar-icon/MenuBarIcon*.png NotiPlace.app/Contents/Resources/
	swiftc src/NotiPlace.swift -o NotiPlace.app/Contents/MacOS/NotiPlace-x86_64 -O -parse-as-library -target x86_64-apple-macos15.0
	swiftc src/NotiPlace.swift -o NotiPlace.app/Contents/MacOS/NotiPlace-arm64 -O -parse-as-library -target arm64-apple-macos15.0
	lipo -create -output NotiPlace.app/Contents/MacOS/NotiPlace NotiPlace.app/Contents/MacOS/NotiPlace-x86_64 NotiPlace.app/Contents/MacOS/NotiPlace-arm64
	rm NotiPlace.app/Contents/MacOS/NotiPlace-x86_64 NotiPlace.app/Contents/MacOS/NotiPlace-arm64
	codesign --entitlements src/NotiPlace.entitlements -fvs - NotiPlace.app

run:
	@open NotiPlace.app

install: build
	@rm -rf /Applications/NotiPlace.app
	@cp -R NotiPlace.app /Applications/NotiPlace.app
	@echo "Installed to /Applications/NotiPlace.app"

clean:
	@rm -rf NotiPlace.app NotiPlace.app.tar.gz .build

test:
	swift tests/NotiPlaceTests.swift
	swiftc src/NotiPlace.swift -typecheck -parse-as-library -target x86_64-apple-macos15.0
	swiftc src/NotiPlace.swift -typecheck -parse-as-library -target arm64-apple-macos15.0

publish:
	@tar --uid=0 --gid=0 -czf NotiPlace.app.tar.gz NotiPlace.app
	@shasum -a 256 NotiPlace.app.tar.gz | cut -d ' ' -f 1
	@echo "don't forget to change the version number"
