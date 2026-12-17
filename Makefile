CONFIG ?= release
APP := dist/Samantha.app
BENCH := dist/SamanthaBench.app
# The dummy app of the end-to-end test. It travels inside the test app.
FIXTURE := $(BENCH)/Contents/Resources/FixtureApp.app
CERT := Samantha Local Signing
# The local certificate from `make cert` when there is one. "-" signs ad hoc, and macOS then forgets permissions on every build.
SIGN_ID ?= $(shell security find-identity -v -p codesigning 2>/dev/null | grep -qF '"$(CERT)"' && echo "$(CERT)" || echo -)

# Where this copy looks for a newer version, such as owner/name. A fork looks at its own releases.
REPOSITORY := $(shell git remote get-url origin 2>/dev/null | sed -nE 's,.*github\.com[:/]([A-Za-z0-9-]+/[A-Za-z0-9._-]+)$$,\1,p' | sed 's/\.git$$//')

.PHONY: app bench-app cert e2e test test-models scan clean

app:
	swift build -c $(CONFIG) --product Samantha
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources/Profiles
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/Samantha" $(APP)/Contents/MacOS/Samantha
	cp Support/Info.plist $(APP)/Contents/Info.plist
	@[ -z "$(REPOSITORY)" ] || plutil -insert SamanthaRepository -string "$(REPOSITORY)" $(APP)/Contents/Info.plist
	cp Profiles/*.json $(APP)/Contents/Resources/Profiles/
	codesign --force --sign "$(SIGN_ID)" $(APP)
	codesign --verify --strict $(APP)
	@echo "Built $(APP)"

# The measurements, as a separate signed app. It isn't part of Samantha and is never released.
bench-app:
	swift build -c $(CONFIG) --product samantha-bench
	swift build -c $(CONFIG) --product FixtureApp
	rm -rf $(BENCH)
	mkdir -p $(BENCH)/Contents/MacOS $(BENCH)/Contents/Resources/Profiles $(FIXTURE)/Contents/MacOS
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/FixtureApp" $(FIXTURE)/Contents/MacOS/FixtureApp
	cp Support/Fixture-Info.plist $(FIXTURE)/Contents/Info.plist
	codesign --force --sign "$(SIGN_ID)" $(FIXTURE)
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/samantha-bench" $(BENCH)/Contents/MacOS/samantha-bench
	cp Support/Bench-Info.plist $(BENCH)/Contents/Info.plist
	cp Profiles/*.json $(BENCH)/Contents/Resources/Profiles/
	codesign --force --sign "$(SIGN_ID)" $(BENCH)
	codesign --verify --strict $(BENCH)
	@echo "Built $(BENCH)"

cert:
	scripts/cert.sh "$(CERT)"

# Its own build folder, so switching between this and `make app` doesn't rebuild everything.
test:
	SAMANTHA_LOGIC_ONLY=1 swift test --scratch-path .build/logic

# Speech, voice and conversation on this Mac, with recorded audio and a stand-in AI. Takes about 15 minutes.
# The first run downloads the models and makes the recordings. Close other programs: the timings depend on it.
test-models:
	swift test --filter SamanthaAppTests
	swift build -c release --product samantha-bench
	@failed=0; for test in queue downloads shortcut commands wake idle switch interrupt talk; do \
		echo "== $$test"; .build/release/samantha-bench $$test > .build/$$test.log 2> .build/$$test.err || failed=1; \
		grep -aoE '(PASS|FAIL)  .*' .build/$$test.log || failed=1; \
		if grep -aq 'FAIL  ' .build/$$test.log; then failed=1; fi; \
	done; exit $$failed

# Scripted tasks in a dummy app, with real clicks and keys. Leave the Mac alone while it runs, about 3 minutes.
# Needs the Accessibility permission for SamanthaBench.app, so it starts with `open` and not from the terminal.
e2e: bench-app
	@rm -f .build/e2e.log; open -W -n $(BENCH) --args e2e --log "$(CURDIR)/.build/e2e.log"; cat .build/e2e.log
	@! grep -q 'FAIL' .build/e2e.log && grep -q 'checks passed' .build/e2e.log

# Run before every push. Looks for secrets and personal details in files and history.
scan:
	scripts/scan.sh

clean:
	rm -rf .build dist
