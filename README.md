# LuaPad-iOS

A native, open-source Lua 5.4 scripting environment for iPhone and iPad.

## Status

Early development — current app version 0.4.0, with 0.5.0 work in progress. The latest iOS build is being rechecked after a Swift compile fix.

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

The 0.5.0 feature implementation is in place. The latest confirmed successful full build is GitHub Actions run 24. Run 27 failed because `extension` was used as a local variable name in the rename function; that reserved-keyword error has been corrected. Run 28 and the follow-up build after the correction are being checked.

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

## Roblox Luau support

LuaPad can open and edit Roblox `.luau` source files alongside regular `.lua` files.

- Detects `.luau` files and keeps the extension when renaming or duplicating scripts
- Adds common Roblox globals, services, datatypes, and methods to autocomplete
- Keeps Roblox Luau scripts in editor-only mode so they are not mistakenly executed by the embedded Lua 5.4 runtime
- The main action button changes to **Export for Studio** for `.luau` files and opens the iOS export/share flow
- Export the selected `.luau` file and open it in Roblox Studio to test it in your own experience

This is an editor and file workflow, not a Roblox client executor. LuaPad does not inject code into Roblox, bypass platform protections, or execute scripts inside another app. The embedded runtime remains Lua 5.4 and is not a Luau runtime. The next major technical milestone is evaluating a genuine Luau runtime that can run scripts inside LuaPad's own isolated sandbox, with Roblox APIs simulated only where explicitly implemented. It will not connect to or execute inside the live Roblox iOS client.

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
