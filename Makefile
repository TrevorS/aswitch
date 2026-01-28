.DEFAULT_GOAL := help

build:
	swift build

test:
	swift test

format:
	swift-format -i -r Sources Tests

lint:
	swiftlint lint --strict Sources Tests

run: build
	.build/debug/audioswitcher $(ARGS)

validate: format lint build test

clean:
	swift package clean

help:
	@echo "aswitch - macOS audio output device switcher"
	@echo ""
	@echo "Targets:"
	@echo "  build      Build the project"
	@echo "  test       Run tests"
	@echo "  format     Format code with swift-format"
	@echo "  lint       Lint code with swiftlint"
	@echo "  run        Run the tool (pass ARGS='...' for arguments)"
	@echo "  validate   Run format, lint, build, and test"
	@echo "  clean      Remove build artifacts"
	@echo "  help       Show this help"

.PHONY: build test format lint run validate clean help
