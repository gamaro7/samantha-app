CONFIG ?= release
APP := dist/Samantha.app
BENCH := dist/SamanthaBench.app
FIXTURE := $(BENCH)/Contents/Resources/FixtureApp.app
BROWSER := $(BENCH)/Contents/Resources/FixtureBrowser.app
CERT := Samantha Local Signing
SIGN_ID ?= $(shell security find-identity -v -p codesigning 2>/dev/null | grep -qF '"$(CERT)"' && echo "$(CERT)" || echo -)

VERSION ?= $(shell git describe --tags --abbrev=0 --match 'v*' 2>/dev/null | sed 's/^v//')
REPOSITORY := $(shell git remote get-url origin 2>/dev/null | sed -nE 's,.*github\.com[:/]([A-Za-z0-9-]+/[A-Za-z0-9._-]+)$$,\1,p' | sed 's/\.git$$//')
PAGE := $(if $(REPOSITORY),$(shell scripts/page.sh "$(REPOSITORY)"))

.PHONY: app art bench-app cert dmg e2e release test test-models scan clean

app:
	swift build -c $(CONFIG) --product Samantha
	swift build -c $(CONFIG) --product samantha-voice
	swift build -c $(CONFIG) --product samantha-remote
	swift build -c $(CONFIG) --product samantha-guard
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources/Profiles $(APP)/Contents/Resources/Remote
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/Samantha" $(APP)/Contents/MacOS/Samantha
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/samantha-voice" $(APP)/Contents/MacOS/samantha-voice
	codesign --force --options runtime --sign "$(SIGN_ID)" $(APP)/Contents/MacOS/samantha-voice
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/samantha-remote" $(APP)/Contents/MacOS/samantha-remote
	codesign --force --options runtime --entitlements Support/Remote.entitlements --sign "$(SIGN_ID)" $(APP)/Contents/MacOS/samantha-remote
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/samantha-guard" $(APP)/Contents/MacOS/samantha-guard
	codesign --force --options runtime --sign "$(SIGN_ID)" $(APP)/Contents/MacOS/samantha-guard
	cp docs/remote/link.js Support/remote-helper.js $(APP)/Contents/Resources/Remote/
	cp Support/Info.plist $(APP)/Contents/Info.plist
	@[ -z "$(VERSION)" ] || plutil -replace CFBundleShortVersionString -string "$(VERSION)" $(APP)/Contents/Info.plist
	@[ -z "$(REPOSITORY)" ] || plutil -insert SamanthaRepository -string "$(REPOSITORY)" $(APP)/Contents/Info.plist
	@[ -z "$(PAGE)" ] || plutil -insert SamanthaPage -string "$(PAGE)" $(APP)/Contents/Info.plist
	cp Profiles/*.json $(APP)/Contents/Resources/Profiles/
	cp Support/AppIcon.icns $(APP)/Contents/Resources/AppIcon.icns
	codesign --force --options runtime --entitlements Support/Samantha.entitlements --sign "$(SIGN_ID)" $(APP)
	codesign --verify --strict $(APP)
	@echo "Built $(APP)"

bench-app:
	swift build -c $(CONFIG) --product samantha-bench
	swift build -c $(CONFIG) --product FixtureApp
	swift build -c $(CONFIG) --product samantha-guard
	rm -rf $(BENCH)
	mkdir -p $(BENCH)/Contents/MacOS $(BENCH)/Contents/Resources/Profiles $(FIXTURE)/Contents/MacOS $(BROWSER)/Contents/MacOS
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/FixtureApp" $(FIXTURE)/Contents/MacOS/FixtureApp
	cp Support/Fixture-Info.plist $(FIXTURE)/Contents/Info.plist
	codesign --force --sign "$(SIGN_ID)" $(FIXTURE)
	cp $(FIXTURE)/Contents/MacOS/FixtureApp $(BROWSER)/Contents/MacOS/FixtureApp
	cp Support/Browser-Info.plist $(BROWSER)/Contents/Info.plist
	codesign --force --sign "$(SIGN_ID)" $(BROWSER)
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/samantha-bench" $(BENCH)/Contents/MacOS/samantha-bench
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/samantha-guard" $(BENCH)/Contents/MacOS/samantha-guard
	codesign --force --options runtime --sign "$(SIGN_ID)" $(BENCH)/Contents/MacOS/samantha-guard
	swift build -c $(CONFIG) --product samantha-voice
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/samantha-voice" $(BENCH)/Contents/MacOS/samantha-voice
	codesign --force --options runtime --sign "$(SIGN_ID)" $(BENCH)/Contents/MacOS/samantha-voice
	cp Support/Bench-Info.plist $(BENCH)/Contents/Info.plist
	cp Profiles/*.json $(BENCH)/Contents/Resources/Profiles/
	codesign --force --sign "$(SIGN_ID)" $(BENCH)
	codesign --verify --strict $(BENCH)
	@echo "Built $(BENCH)"

cert:
	scripts/cert.sh "$(CERT)"

art:
	swift build -c $(CONFIG) --product samantha-bench
	"$$(swift build -c $(CONFIG) --show-bin-path)/samantha-bench" icon --to .build/AppIcon.iconset
	iconutil -c icns .build/AppIcon.iconset -o Support/AppIcon.icns
	"$$(swift build -c $(CONFIG) --show-bin-path)/samantha-bench" touch-icon --to docs/touch-icon.png
	"$$(swift build -c $(CONFIG) --show-bin-path)/samantha-bench" dmg-background --to Support
	rm -rf .build/pictures
	"$$(swift build -c $(CONFIG) --show-bin-path)/samantha-bench" readme-pictures --to .build/pictures
	for picture in .build/pictures/*.png; do cwebp -quiet -q 88 -m 6 "$$picture" -o "docs/images/$$(basename "$$picture" .png).webp" || exit 1; done
	cp .build/pictures/samantha.gif docs/images/

dmg: app
	python3 -m venv .build/dmgbuild
	.build/dmgbuild/bin/pip install --quiet --disable-pip-version-check --require-hashes --no-deps --only-binary=:all: -r Support/dmg-requirements.txt
	.build/dmgbuild/bin/dmgbuild -s Support/dmg.json Samantha dist/Samantha.dmg
	codesign --force --sign "$(SIGN_ID)" dist/Samantha.dmg
	codesign --verify --strict dist/Samantha.dmg
	@echo "Built dist/Samantha.dmg"

test:
	SAMANTHA_LOGIC_ONLY=1 swift test --scratch-path .build/logic

test-models:
	swift test --filter SamanthaAppTests
	swift build -c release --product samantha-bench
	@failed=0; for test in queue downloads shortcut commands wake idle switch interrupt talk; do \
		echo "== $$test"; .build/release/samantha-bench $$test > .build/$$test.log 2> .build/$$test.err || failed=1; \
		grep -aoE '(PASS|FAIL)  .*' .build/$$test.log || failed=1; \
		if grep -aq 'FAIL  ' .build/$$test.log; then failed=1; fi; \
	done; exit $$failed

e2e: bench-app
	@rm -f .build/e2e.log .build/e2e-passed; open -W -n $(BENCH) --args e2e --log "$(CURDIR)/.build/e2e.log"; cat .build/e2e.log
	@! grep -q 'FAIL' .build/e2e.log && grep -q 'checks passed' .build/e2e.log
	@[ -n "$$(git status --porcelain)" ] || git rev-parse HEAD > .build/e2e-passed

release:
	scripts/release.sh "$(V)"

scan:
	scripts/scan.sh

clean:
	rm -rf .build dist
