# LuaPad-iOS

A native, open-source Lua 5.4 scripting environment for iPhone and iPad.

## Status

Early development — version 0.3.0.

## Features

- Native SwiftUI interface for iPhone and iPad
- Embedded Lua 5.4 runtime
- Monospaced code editor with Lua syntax highlighting
- Highlighted strings, keywords, numbers, function calls, and comments
- Run Lua scripts locally
- Capture multi-argument `print()` output in the console
- Timestamped console output and execution messages
- Show Lua execution errors
- Import and export Lua source files
- Command-R keyboard shortcut to run the current script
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
- Multi-file project management is not implemented yet.
- Lua scripts run locally; there is no remote execution service.

## License

LuaPad's original code is licensed under the MIT License. LuaSwift and Lua retain their respective licenses; see their upstream repositories for notices.
