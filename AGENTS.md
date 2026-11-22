# Working in this repo

DeskBar is a native macOS taskbar replacement built with Swift/AppKit and Swift Package Manager. This repository is a fork of rajeshgoli/deskbar, maintained independently; `main` here is what its users run from `/Applications/DeskBar.app`.

- Run `swift test` before proposing a change.
- Install and restart with `bash scripts/install.sh`. Test- or docs-only changes need no install.
- The install signs with the machine's persistent self-signed certificate (see Code signing in the README). Never install an ad-hoc-signed build: it loses the Accessibility and Screen Recording grants.
- Quit DeskBar with `pkill -x DeskBar` (SIGTERM), never `kill -9`, so it restores the Dock on the way out.

## Repo reference

- `Sources/DeskBar/App/` - `AppDelegate`, single-instance lock, permissions
- `Sources/DeskBar/Services/` - `WindowManager` (window list), `AccessibilityService`, `ThumbnailService`, `WindowSwitcherService` (Option+Tab), `DockManager`
- `Sources/DeskBar/Views/` - `TaskbarPanel`, `TaskbarContentView`, `TaskButtonView`, `SettingsView`
- `Sources/DeskBar/Plugins/SMPlugin/` - upstream's Session Manager plugin; polls the `sm` server's `/sessions` and `/session-obligations`
- `Tests/DeskBarTests/` - unit tests (`swift test`)
- `scripts/` - `install.sh`, `setup-signing.sh`, `package.sh`
- `SPEC.md` - product spec
