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
- Command-R keyboard shortcut to run the current script
- Command-N keyboard shortcut to create a script
- Command-Option-W keyboard shortcut to close the current tab
- Uses Lua's safe standard-library subset
- No accounts, subscriptions, or analytics

## Planned development

The next planned milestone is **0.5.0**. These items are planned work, not features currently available in the app.

### Editor improvements
- Lua autocomplete for keywords, standard-library functions, and names in the current script
- Find and replace
- Go to line
- Matching-bracket highlighting
- Improved line-number alignment while scrolling and wrapping

### Executor improvements
- Clearer runtime errors with script line and location information where LuaSwift exposes it
- Execution history
- More useful run-state feedback
- Investigate safe script interruption for a functional Stop control

### Script and project management
- Rename and duplicate script tabs
- Export all scripts together as a project
- More reliable script storage and recovery

### Development order
1. Verify and restore a passing iOS build before adding new features.
2. Fix the current keyboard-shortcut change or remove it if it cannot be made reliable.
3. Improve executor errors and execution-state handling.
4. Add editor navigation and autocomplete.
5. Add project export and script-management improvements.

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
