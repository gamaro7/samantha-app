CONFIG ?= release
APP := dist/Samantha.app
BENCH := dist/SamanthaBench.app
CERT := Samantha Local Signing
# The local certificate from `make cert` when there is one. "-" signs ad hoc, and macOS then forgets permissions on every build.
SIGN_ID ?= $(shell security find-identity -v -p codesigning 2>/dev/null | grep -qF '"$(CERT)"' && echo "$(CERT)" || echo -)

.PHONY: app bench-app cert test test-models scan clean

app:
	swift build -c $(CONFIG) --product Samantha
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources/Profiles
	cp "$$(swift build -c $(CONFIG) --show-bin-path)/Samantha" $(APP)/Contents/MacOS/Samantha
	cp Support/Info.plist $(APP)/Contents/Info.plist
	cp Profiles/*.json $(APP)/Contents/Resources/Profiles/
	codesign --force --sign "$(SIGN_ID)" $(APP)
	codesign --verify --strict $(APP)
	@echo "Built $(APP)"

# The measurements, as a separate signed app. It isn't part of Samantha and is never released.
bench-app:
	swift build -c $(CONFIG) --product samantha-bench
	rm -rf $(BENCH)
	mkdir -p $(BENCH)/Contents/MacOS $(BENCH)/Contents/Resources/Profiles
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
	swift build -c release --product samantha-bench
	@failed=0; for test in queue downloads shortcut commands wake idle switch interrupt talk; do \
		echo "== $$test"; .build/release/samantha-bench $$test > .build/$$test.log 2> .build/$$test.err || failed=1; \
		grep -aoE '(PASS|FAIL)  .*' .build/$$test.log || failed=1; \
		if grep -aq 'FAIL  ' .build/$$test.log; then failed=1; fi; \
	done; exit $$failed

# Run before every push. Looks for secrets and personal details in files and history.
scan:
	scripts/scan.sh

clean:
	rm -rf .build dist
