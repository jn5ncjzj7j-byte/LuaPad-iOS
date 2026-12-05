# Bedrock Toolkit for iOS

A free, open-source companion toolkit for Minecraft Bedrock on iPhone and iPad.

## Status

Version 0.1.1 — profile management update in progress. The former LuaPad editor has been replaced by Bedrock Toolkit.

## Current implementation

- Export saved client profiles as a JSON backup
- Import and validate JSON profile backups
- Search imported resource-pack files
- View imported pack file size and modification date

- Native SwiftUI app for iPhone and iPad
- Overview dashboard
- Reads the maximum refresh rate reported by iOS
- Reads current device thermal state and Low Power Mode status
- Clearly distinguishes device refresh capability from Minecraft's actual FPS
- Saved client profiles
- Create, edit, duplicate, select, and delete profiles
- Prevents deleting the final remaining profile
- FPS and render-distance preferences stored per profile
- HUD preference toggles stored in profiles
- Import .mcpack, .mcaddon, and .zip files into the app's private storage
- Export imported pack files through the iOS Files export flow
- Delete imported pack files
- No accounts, subscriptions, analytics, or paid feature locks

## Important iOS limitations

The official Minecraft Bedrock app does not expose a public native plugin API for third-party .dylib files. Public iOS APIs also do not let another app change Minecraft's internal frame-rate cap, render distance, or draw a live overlay over Minecraft.

For that reason:
- The FPS preference is a saved profile value, not an FPS unlock.
- The refresh-rate reading is the maximum reported by iOS, not Minecraft's live FPS.
- HUD options are saved preferences and do not overlay the official game.
- Imported packs are stored by this app. Export a pack to Files and open it with Minecraft if iOS offers Minecraft as a destination. Direct installation is not performed by this app.
- A native .dylib cannot run by itself; it needs a host app that loads it. Minecraft Bedrock on iOS does not provide a supported third-party dylib loading interface.

The project will only mark a feature complete when it is implemented and verified.

## Next development work

1. Profile import and export.
2. Resource-pack metadata, search, and validation.
3. Verify supported document handoff to Minecraft on a real iPad.
4. Research supported ways to read device performance data.
5. Investigate legitimate FPS integration. Do not advertise an FPS unlock unless it is demonstrated on-device.
6. Add accessibility, iPad layout refinements, and automated tests.

## Build with GitHub Actions

Every push to main runs the iOS build workflow. It builds the simulator app and an unsigned device IPA. Download the BedrockToolkit-unsigned-IPA artifact from the latest successful run.

The IPA is unsigned and must be signed with your Apple account using a compatible sideloading app before installation. It is not a TestFlight or App Store build. Artifacts are retained for 14 days.

## Local build

1. Install Xcode and XcodeGen on a Mac.
2. Run xcodegen generate.
3. Open BedrockToolkit.xcodeproj in Xcode.
4. Build the BedrockToolkit scheme for an iOS simulator or device.

## License

The project is licensed under the MIT License.
