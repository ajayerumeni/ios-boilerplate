# Single entry point for verification. `make check` is the gate.
.PHONY: help doctor sim skills format format-check lint strings build test unit quick shots feature paywall-liquid check clean

PROJECT  := Scaffold.xcodeproj
SCHEME   := Scaffold
TESTPLAN := AllTests
DEVICE   := iPhone 17
# Each installed runtime can carry its own "iPhone 17", so the name alone is ambiguous.
# Use the one on the runtime matching the selected Xcode's simulator SDK, by UDID.
# One OS version can head several sections (CI's image lists iOS 27.2 twice), so every
# header is checked rather than taking the first section's range.
SIM_OS    = $(shell xcrun --sdk iphonesimulator --show-sdk-version)
SIM_ID    = $(shell xcrun simctl list devices available | awk -v os='-- iOS $(SIM_OS) --' -v dev='$(DEVICE) ' \
	'/^-- /{on=($$0==os); next} {sub(/^ +/,"")} on && index($$0,dev)==1 {id=substr($$0,length(dev)+2,36); if (id ~ /^[0-9A-F-]+$$/ && length(id)==36) {print id; exit}}')
DEST      = platform=iOS Simulator,id=$(SIM_ID)
REQUIRE_SIM = [ -n "$(SIM_ID)" ] || { echo "error: no available $(DEVICE) on iOS $(SIM_OS). Available:"; xcrun simctl list devices available; exit 1; }

# Tools run through mise, so the version in mise.toml is the one that runs whether or
# not the shell activates mise and whatever else is on PATH.
TOOL := mise exec --

CI_XCODE := $(shell sed -nE "s/^ *XCODE_VERSION: '([^']+)'.*/\1/p" .github/workflows/ci.yml)

# Unset locally. CI points it at the directory it caches and pre-resolves packages into,
# so the build reuses those checkouts and binary artifacts instead of fetching them again.
PACKAGES_DIR ?=
XCODEBUILD   := xcodebuild $(if $(PACKAGES_DIR),-clonedSourcePackagesDirPath '$(PACKAGES_DIR)')

# A test identifier that narrows `unit`, e.g. ONLY=ScaffoldTests/HomeViewModelTests. Empty runs
# every unit test.
ONLY ?=

SHOTS_DIR := .shots

SKILLS_CLI   := DISABLE_TELEMETRY=1 npx -y skills@1.10.1
APPLE_SKILLS := swiftui-specialist swiftui-whats-new-27 xctrace

help: ## Show available targets
	@grep -E '^[a-z-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

# Xcode drift only warns: a point release ahead of CI is usually harmless, and a hard
# failure would block work until CI's image catches up.
doctor: ## Assert pinned tools are installed; warn when Xcode differs from CI
	@command -v mise >/dev/null || { echo "error: mise is not installed. See https://mise.jdx.dev/getting-started.html"; exit 1; }
	@mise install --dry-run-code >/dev/null 2>&1 || { echo "error: pinned tools are missing or stale. Run: mise install"; exit 1; }
	@xcode="$$(xcodebuild -version | sed -n 's/^Xcode //p')"; \
		[ "$$xcode" = "$(CI_XCODE)" ] || echo "warning: Xcode is $$xcode but CI pins $(CI_XCODE) (.github/workflows/ci.yml)."
	@# Secrets.xcconfig is included last, so a key it repeats overrides Shared.xcconfig even when
	@# blank. Only key names are matched; no value is printed.
	@! grep -qE '^[[:space:]]*(DEVELOPMENT_TEAM|APP_BUNDLE_ID|APP_NAME|APP_URL_SCHEME|API_BASE_URL|APP_GROUP_ID|POSTHOG_HOST|PRIVACY_POLICY_URL|TERMS_OF_USE_URL|SUPPORT_EMAIL|APP_STORE_ID)[[:space:]]*=' Config/Secrets.xcconfig 2>/dev/null \
		|| echo "warning: Config/Secrets.xcconfig sets a key that belongs in Config/Shared.xcconfig, overriding it. See docs/configuration.md."

# XCUITest launches intermittently fail preflight with "Busy" when the simulator is
# still starting. Booting and waiting first makes runs deterministic.
sim: ## Boot the test simulator and wait for it
	@$(REQUIRE_SIM); xcrun simctl bootstatus "$(SIM_ID)" -b >/dev/null

# skills-lock.json pins the third-party skills. Apple's come from the selected Xcode, so
# they track the toolchain and are never committed. Both land in .agents/skills/ (read by
# Codex, Cursor and others) with a link in .claude/skills/, the layout the skills CLI uses.
# `xcrun agent` is a wrapper for `mcpbridge run-agent`. Call mcpbridge directly: when Xcode
# lacks a tool, xcrun falls back to PATH, and other agent CLIs install a binary named `agent`.
skills: ## Restore agent skills: skills-lock.json, then Apple's from Xcode
	@$(SKILLS_CLI) install --agent claude-code --frozen-lockfile
	@set -e; tmp="$$(mktemp -d)"; trap 'rm -rf "$${tmp:?}"' EXIT; \
		xcrun mcpbridge run-agent skills export --output-dir "$$tmp" >/dev/null \
			|| { echo "error: Xcode could not export its skills. This needs Xcode $(CI_XCODE), the version CI pins."; exit 1; }; \
		for s in $(APPLE_SKILLS); do \
			[ -d "$$tmp/$$s" ] || { echo "error: this Xcode does not ship the $$s skill."; exit 1; }; \
			rm -rf ".agents/skills/$$s"; cp -R "$$tmp/$$s" ".agents/skills/$$s"; \
			ln -sfn "../../.agents/skills/$$s" ".claude/skills/$$s"; \
		done; \
		echo "Copied from Xcode: $(APPLE_SKILLS)"

format: ## Rewrite sources in place
	@$(TOOL) swiftformat .

format-check: ## Fail if sources are unformatted
	@$(TOOL) swiftformat . --lint

lint: strings ## Fail on lint violations and string catalog gaps
	@$(TOOL) swiftlint lint --strict

strings: ## Fail when a string catalog has an untranslated, stale or missing key
	@./scripts/check-strings.py

# Release, because `test` already compiles Debug and Release-only code (the `#else` side of
# `#if DEBUG`, the production build environment) is otherwise first compiled by the
# TestFlight archive.
build: ## Build the Release configuration for the simulator
	@$(REQUIRE_SIM)
	@set -o pipefail && $(XCODEBUILD) build \
		-project $(PROJECT) -scheme $(SCHEME) -configuration Release \
		-destination '$(DEST)' -showBuildTimingSummary | $(TOOL) xcbeautify

test: sim ## Run the full test plan
	@rm -rf TestResults.xcresult
	@set -o pipefail && $(XCODEBUILD) test \
		-project $(PROJECT) -scheme $(SCHEME) \
		-testPlan $(TESTPLAN) -destination '$(DEST)' \
		-enableCodeCoverage YES \
		-resultBundlePath TestResults.xcresult | $(TOOL) xcbeautify

unit: sim ## Run unit tests only; ONLY=<Target/Suite> narrows them
	@set -o pipefail && $(XCODEBUILD) test \
		-project $(PROJECT) -scheme $(SCHEME) \
		-testPlan $(TESTPLAN) -destination '$(DEST)' \
		-only-testing:'$(or $(ONLY),$(SCHEME)Tests)' | $(TOOL) xcbeautify

quick: format-check lint unit ## Fast inner loop: format, lint, unit tests

# For review, not a gate: ScreenshotTests skips itself unless SCREENSHOTS reaches the runner,
# which xcodebuild does for TEST_RUNNER_SCREENSHOTS with the prefix stripped.
shots: sim ## Screenshot onboarding, Home and Settings at default and largest text into .shots/
	@rm -rf Shots.xcresult "$(SHOTS_DIR)"
	@set -o pipefail && TEST_RUNNER_SCREENSHOTS=1 $(XCODEBUILD) test \
		-project $(PROJECT) -scheme $(SCHEME) \
		-testPlan $(TESTPLAN) -destination '$(DEST)' \
		-only-testing:$(SCHEME)UITests/ScreenshotTests \
		-resultBundlePath Shots.xcresult | $(TOOL) xcbeautify
	@mkdir -p "$(SHOTS_DIR)"
	@xcrun xcresulttool export attachments --path Shots.xcresult --output-path "$(SHOTS_DIR)"
	@echo "Screenshots in $(SHOTS_DIR)/"

feature: ## Generate a feature: make feature NAME=Journal [LAYERS=presentation,domain,data]
	@[ -n "$(NAME)" ] || { echo "usage: make feature NAME=Journal [LAYERS=presentation,domain,data]"; exit 1; }
	@./scripts/new-feature.py '$(NAME)' $(if $(LAYERS),--layers '$(LAYERS)')

paywall-liquid: ## Print the localized Liquid blocks to paste into the paywall editor
	@./scripts/paywall-liquid.py

check: doctor format-check lint build test ## The gate

clean: ## Remove build artefacts
	@rm -rf TestResults.xcresult Shots.xcresult $(SHOTS_DIR)
