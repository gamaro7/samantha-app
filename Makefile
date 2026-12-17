CONFIG ?= release
APP := dist/Samantha.app
# "-" signs ad hoc. `make cert` (Phase 1) adds a stable local identity.
SIGN_ID ?= -

.PHONY: app test scan clean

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

test:
	swift test

# Run before every push. Looks for secrets and personal details in files and history.
scan:
	scripts/scan.sh

clean:
	rm -rf .build dist
