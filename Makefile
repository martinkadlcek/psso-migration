.PHONY: check lint test test-scripts test-config build demo dist clean

RES := pSSO Migration/Resources
APP := pSSO Migration

check: lint test build

lint:
	shellcheck "$(RES)"/*.sh scripts/*.sh scripts/postinstall tests/test-disconnect.sh
	plutil -lint -s "$(RES)"/*/Localizable.strings examples/* Config/App.entitlements "$(APP).xcodeproj/project.pbxproj"

test: test-scripts test-config

test-scripts:
	bash tests/test-demobilize.sh
	bash tests/test-disconnect.sh

test-config:
	mkdir -p build
	swiftc -o build/config-tests tests/config/main.swift \
		"$(APP)/Logic/AppConfig.swift" "$(APP)/Logic/AppLog.swift" \
		"$(APP)/Logic/DemoMode.swift" "$(APP)/Logic/CurrentUser.swift"
	build/config-tests examples/demo-config.plist examples/psso-migration.mobileconfig \
		Config/Project.xcconfig docs/configuration.md

build:
	xcodebuild -project "$(APP).xcodeproj" -scheme "$(APP)" -configuration Debug \
		-derivedDataPath build CODE_SIGN_IDENTITY=- build -quiet

demo:
	scripts/run-demo.sh

dist:
	scripts/build.sh

clean:
	rm -rf build dist
