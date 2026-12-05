# LuaPad-iOS

A native, open-source Lua 5.4 scripting environment for iPhone and iPad.

## Status

Early development — current app version 0.4.0, with 0.5.0 work in progress. The Roblox-specific editor mode has been removed. A fresh iOS build is running for this change.

## Features

- Native SwiftUI interface for iPhone and iPad
- Embedded Lua 5.4 runtime
- Monospaced code editor with Lua syntax highlighting
- Lua autocomplete for keywords, standard-library names, and identifiers in the current script
- Matching-bracket highlighting
- Visual line numbers that account for wrapped editor lines
- Find and replace across the current script
- Go to line navigation
- Multiple script tabs with independent source buffers
- Script tabs and source text saved between app launches
- Create, switch, close, rename, and duplicate script tabs
- Run Lua scripts locally with an interruptible execution hook
- Capture multi-argument `print()` output in the console
- Timestamped console output and execution messages
- Execution history for the current app session
- Lua errors display their source line when Lua provides one
- Import Lua source files into separate tabs
- Import and export all scripts together as a JSON project
- Export the currently selected script
- Command-R keyboard shortcut to run the current script
- Command-N keyboard shortcut to create a script
- Command-Option-W keyboard shortcut to close the current tab
- Ctrl-R to run, Ctrl-N to create a script, Ctrl-S to export, and Ctrl-W to close the current tab when using a Windows-style keyboard
- Uses Lua's safe standard-library subset
- No accounts, subscriptions, or analytics

## Current progress

The 0.5.0 Lua editor feature implementation is in place. GitHub Actions run 30 confirmed the previous code builds successfully. A new build is required after the Roblox-specific code removal.

### Completed in the 0.5.0 development cycle
- Fixed the editor-model initialization order that caused a previous Swift build failure
- Added interruptible Lua execution using LuaSwift instruction-count hooks
- Connected the Stop control to request cancellation and report when execution stops
- Added running-state feedback
- Added Lua keyword, standard-library, and current-script identifier suggestions
- Added find and replace, go to line, and matching-bracket highlighting
- Improved line-number alignment for wrapped visual lines
- Added execution history and source-line information for Lua errors
- Added script rename and duplicate actions
- Added JSON project import and export for all scripts
- Added support for Windows-style Ctrl keyboard shortcuts

### Remaining verification
- Confirm the latest GitHub Actions build passes
- Test Stop, editor navigation, autocomplete, project import/export, and keyboard shortcuts on a physical iPhone or iPad
- Check long-running native Lua operations, which may not respond immediately to Stop
- Prepare and verify the 0.5.0 release

The app is still version 0.4.0. The 0.5.0 work should not be considered a released version until device testing and release checks are complete.


## iOS device build

Every push to `main` now builds both the simulator app and an unsigned device IPA in GitHub Actions. Open the latest successful run under the repository's Actions tab and download the `LuaPad-unsigned-IPA` artifact.

The IPA is built for physical iPhone and iPad hardware, but it is unsigned. It must be signed with your own Apple account by a compatible local sideloading/signing app before iOS will install it. It is not a TestFlight or App Store build. The artifact is retained for 14 days.

## Project scope

LuaPad is a standalone Lua 5.4 editor and local scripting environment. Roblox-specific `.luau` editing, Roblox autocomplete, and Studio export actions have been removed. It does not load code into third-party apps.

## Build

1. Install Xcode and XcodeGen on a Mac.
2. Run `xcodegen generate` in the repository.
3. Open `LuaPad.xcodeproj` in Xcode.
4. Allow Swift Package Manager to resolve dependencies.
5. Select an iOS simulator or connected device and build.

The project uses [LuaSwift](https://github.com/tomsci/LuaSwift), which bundles Lua 5.4 and is MIT licensed.

## Security

Scripts execute inside the app's embedded Lua virtual machine. LuaPad opens Lua's safe standard-library subset rather than the full IO, OS, package, and debug libraries. This limits access to host capabilities, but scripts from untrusted sources should still be treated carefully. LuaPad does not inject into other apps, inspect other apps' memory, or bypass iOS sandboxing.

## Current limitations

- Stop requests interruption between Lua instruction batches; it may not immediately interrupt a script blocked inside a native operation, and physical-device testing is still pending.
- Syntax highlighting is a lightweight editor highlighter, not a full language server.
- Scripts are stored locally in the app's preferences and are not synced between devices.
- Lua scripts run locally; there is no remote execution service.

## License

LuaPad's original code is licensed under the MIT License. LuaSwift and Lua retain their respective licenses; see their upstream repositories for notices.
