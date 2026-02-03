# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Is

aswitch is a macOS CLI tool for listing and switching audio output devices using CoreAudio (AudioToolbox) directly — no dependencies.

## Commands

```bash
make              # Show help (default target)
make build        # swift build
make test         # swift test (22 XCTest integration tests)
make format       # swift-format -i -r Sources Tests
make lint         # swiftlint lint --strict Sources Tests
make validate     # format → lint → build → test
make run          # Build and run (ARGS='...' for arguments)
make clean        # swift package clean
```

Run a single test:

```bash
swift test --filter AudioSwitcherTests/testListJSON
```

## Architecture

Single-file CLI (`Sources/main.swift`) with top-level code — no library target. Code is organized into sections:

- **Utilities** — `fail()` for error handling
- **CoreAudio helpers** — device enumeration, get/set default output
- **Output** — JSON formatting, device info construction
- **Commands** — `cmdList`, `cmdGet`, `cmdSet`, `resolve`
- **Main** — argument parsing and dispatch

Tests (`Tests/AudioSwitcherTests.swift`) are integration tests that invoke the built binary via `Process` and assert on stdout/stderr/exit code.

The binary is at `.build/debug/audioswitcher`. The Package.swift target is named `audioswitcher`.

## CLI Interface

Subcommands: `list` (default), `get`, `set <device>`. Bare numeric/string args are treated as implicit `set` for backwards compatibility.

- `list` — numbered output devices, `*` marks default
- `get` — prints current default device name
- `set <device>` — switch by index, case-insensitive name substring, or exact CoreAudio UID
- `--json` — structured JSON output; all commands return `{index, name, uid, default}` shape
- `-h`/`--help` — usage info
- Errors go to stderr with non-zero exit

## Tooling

- **Formatter**: `swift-format` (installed via Homebrew)
- **Linter**: `swiftlint` with `.swiftlint.yml` disabling rules that conflict with swift-format (`opening_brace`, `trailing_comma`) and rules unsuited for a small CLI (`identifier_name`, `large_tuple`, `force_cast`)
