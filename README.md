# LuaPad-iOS

A native, open-source Lua 5.4 scripting environment for iPhone and iPad.

## Status

Early development — version 0.4.0.

## Features

- Native SwiftUI interface for iPhone and iPad
- Embedded Lua 5.4 runtime
- Monospaced code editor with Lua syntax highlighting
- Line-number gutter beside the editor
- Multiple script tabs with independent source buffers
- Script tabs and source text saved between app launches
- Create, switch, and close script tabs
- Run Lua scripts locally
- Capture multi-argument `print()` output in the console
- Timestamped console output and execution messages
- Show Lua execution errors
- Import Lua source files into separate tabs
- Export the currently selected script
- Command-R and Ctrl-R keyboard shortcuts to run the current script
- Command-N and Ctrl-N keyboard shortcuts to create a script
- Ctrl-S keyboard shortcut to export the current script
- Command-Option-W and Ctrl-W keyboard shortcuts to close the current tab
- Standard text-editing shortcuts such as Ctrl-Z, Ctrl-A, Ctrl-C, and Ctrl-V are handled by iPadOS
- Uses Lua's safe standard-library subset
- No accounts, subscriptions, or analytics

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

- The Stop control does not yet interrupt a running script.
- Syntax highlighting is a lightweight editor highlighter, not a full language server.
- Line numbers currently count source lines; wrapped visual lines are not separately numbered.
- Scripts are stored locally in the app's preferences and are not synced between devices.
- Only the selected script can be exported at a time.
- Lua scripts run locally; there is no remote execution service.

## License

LuaPad's original code is licensed under the MIT License. LuaSwift and Lua retain their respective licenses; see their upstream repositories for notices.
