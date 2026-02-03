.DEFAULT_GOAL := help
PREFIX ?= $(HOME)/.local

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

release:
	swift build -c release

install: release
	install -d $(PREFIX)/bin $(PREFIX)/share/man/man1
	install .build/release/audioswitcher $(PREFIX)/bin/aswitch
	install -m 644 aswitch.1 $(PREFIX)/share/man/man1/

uninstall:
	rm -f $(PREFIX)/bin/aswitch
	rm -f $(PREFIX)/share/man/man1/aswitch.1

help:
	@echo "aswitch - macOS audio output device switcher"
	@echo ""
	@echo "Targets:"
	@echo "  build      Build the project (debug)"
	@echo "  release    Build the project (release)"
	@echo "  test       Run tests"
	@echo "  format     Format code with swift-format"
	@echo "  lint       Lint code with swiftlint"
	@echo "  run        Run the tool (pass ARGS='...' for arguments)"
	@echo "  validate   Run format, lint, build, and test"
	@echo "  install    Install to PREFIX (default: ~/.local)"
	@echo "  uninstall  Remove installed files"
	@echo "  clean      Remove build artifacts"
	@echo "  help       Show this help"

.PHONY: build release test format lint run validate install uninstall clean help
