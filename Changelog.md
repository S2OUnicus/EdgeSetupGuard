# Changelog

All notable project changes are recorded here.

## v1.0.1 — 2026-08-18

### Fixed

- Fixed a Windows PowerShell 5.1 parser failure in the French UI strings. PowerShell treats the typographic right single quotation mark (`U+2019`) as a quotation delimiter, so phrases such as `l’état` could terminate a single-quoted string unexpectedly and cause cascading `ParserError` messages.
- Re-encoded the affected French apostrophes as PowerShell-safe escaped ASCII apostrophes while preserving the displayed French text.
- Added a release validation check that rejects smart quotation marks (`U+2018`, `U+2019`, `U+201C`, `U+201D`) in the PowerShell source.

## v1.0.0 — 2026-08-18

First public release of **Edge Setup Guard / Edge 自動セットアップ監視ガード**.

### Added

- Interactive index screen with:
  - Language selection
  - Initialization
  - Maximum blocking profile
  - Status inspection
  - Selective rule application
  - Selective rule removal
  - Rule descriptions
  - Command help
  - Chromium bootstrap
  - Exit
- Eight UI languages: Japanese, English, Chinese, Korean, French, German, Spanish, and Sinhala.
- System UI language detection with English fallback.
- UAC self-elevation for the main PowerShell script.
- Base Edge setup/update policy block and browser-process firewall block.
- Persistent SYSTEM watchdog at startup and once per hour.
- Four optional rule states:
  - `EnableAppLockerBlock`
  - `StrictSharedUpdaterBlock`
  - `AcceptSharedUpdaterImpact`
  - `AutoRemoveEdge`
- Four removal actions:
  - `DisableAppLockerBlock`
  - `DisableStrictSharedUpdaterBlock`
  - `ForbidAcceptSharedUpdaterImpact`
  - `InstallEdge`
- Pre-block registry/service/task baseline.
- AppLocker baseline preservation.
- Chromium bootstrap that downloads directly without a system browser, supports download-only mode, custom paths, portable extraction, desktop shortcut creation, and launch.
- Emergency documentation `0x01` in all eight menu languages.
- `0x01-Fix.bat` automatic recovery tool with UAC elevation.
- English/Japanese changelog and license files.
- English, Japanese, Chinese, Korean, and Spanish README files.

### Changed

- Reworked AppLocker safety after the 0x01 incident:
  - Added the signed packaged-app compatibility allow rule.
  - Added preflight validation for the packaged-app rule.
  - Added preflight checks for critical recovery executables.
  - Refuses automatic AppLocker changes when unrelated existing rules are detected.
  - Limits legacy project-rule detection to known historical rule names rather than every rule beginning with `S2O`.
- Strict shared-updater restoration now also handles services/tasks created after the initial baseline so project actions do not leave newly created items disabled.
- Chromium architecture detection now uses the operating-system architecture rather than only the current PowerShell process architecture.
- Main script standardized to UTF-8 with BOM and CRLF for Windows PowerShell 5.1.
- UAC self-elevation now preserves the original command-line mode, language, switches, and `-NoWatchdog` state.
- Hosts-file editing now preserves the existing file encoding instead of forcing ASCII, preventing unrelated localized comments or entries from being damaged.

### Emergency case 0x01

An internal pre-release AppLocker implementation enabled executable enforcement without a compatible packaged-app allow collection. On affected systems this could block packaged built-in applications such as Notepad, Store, and Calculator, and could also make common PowerShell launch paths unavailable.

Recovery was documented and automated:

1. Remove the old watchdog tasks.
2. Disable the saved watchdog configuration.
3. Restore the saved pre-project AppLocker baseline when available.
4. Otherwise apply an empty local AppLocker policy.
5. Refresh computer policy.
6. Restart when appropriate.

See [`Doc/Emergence/0x01.md`](Doc/Emergence/0x01.md).

## Internal development history

### v0.9.4 — 2026-08-18

- Added Chromium bootstrap submenu and direct snapshot download.
- Added default Downloads/Documents paths, portable extraction, shortcut creation, and folder backup.

### v0.9.3 — 2026-08-18

- Added UAC self-elevation to the main script and emergency BAT.
- Added automatic recovery tool for emergency 0x01.

### v0.9.2 — 2026-08-18

- Rebuilt AppLocker rules to preserve packaged built-in applications.
- Added emergency 0x01 documentation in eight languages.

### v0.9.1 — 2026-08-18

- Added interactive menu, eight-language UI, initialization, selective apply/remove, status, rule descriptions, and command help.

### v0.2.1 — 2026-08-18

- Replaced fragile `schtasks.exe` watchdog deletion/creation flow with ScheduledTasks cmdlets.
- Corrected empty AppLocker policy parsing.

### v0.2.0 — 2026-08-18

- Rebuilt the script for Windows PowerShell 5.1 with UTF-8 BOM.
- Added Apply, Status, Restore/Initialize concepts and multi-layer blocking.

### v0.1.0 — 2026-08-17

- Initial internal prototype for blocking Edge Stable installation/update paths, firewall access, updater activity, and optional removal.
