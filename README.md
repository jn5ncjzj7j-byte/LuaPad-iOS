# LuaPad-iOS

A native, open-source Lua 5.4 scripting environment for iPhone and iPad.

## Status

Early development — version 0.1.0. The first milestone establishes the SwiftUI app, embedded Lua runtime, editor, console, and document import/export. LuaPad is a standalone scripting app; it does not inject code into other apps.

## Features

- Native SwiftUI interface for iPhone and iPad
- Embedded Lua 5.4 runtime
- Script editor and execution console
- Run and stop controls
- Import and export Lua files
- Local script execution
- No accounts, subscriptions, or analytics

## Build

1. Install Xcode and XcodeGen on a Mac.
2. Run `xcodegen generate` in the repository.
3. Open `LuaPad.xcodeproj` in Xcode.
4. Allow Swift Package Manager to resolve dependencies.
5. Select an iOS simulator or connected device and build.

The project uses [LuaSwift](https://github.com/tomsci/LuaSwift), which bundles Lua 5.4 and is MIT licensed.

## Security

Scripts run inside the app's embedded Lua virtual machine. LuaPad does not inject into other apps, inspect other apps' memory, or bypass iOS sandboxing. Treat scripts from untrusted sources carefully.

## License

LuaPad's original code is licensed under the MIT License. LuaSwift and Lua retain their respective licenses; see their upstream repositories for notices.
