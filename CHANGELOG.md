# Changelog

All notable changes to VolumeRemote are documented here.

## [Unreleased]

### Added
- `AppTheme` — `@Observable` class for dynamic theming; 3 skins (Arctic/Ember/Sand), 5 CutePalette variants, 3 dial styles, cached color tokens, typography + shape + animation tokens
- `MockRemoteController` — stub `RemoteControlling` implementation for SwiftUI Previews; lives in `VolumeRemoteiOS/Mock/`
- `Color(hex:)` initializer on `SwiftUI.Color` — hex-string extension used by AppTheme
- AppTheme injected at app root — `.environment(theme)` + `.preferredColorScheme(theme.colorScheme)` in `VolumeRemoteiOSApp`

## [1.0.0] — 2026-06-04

### Added
- Pairing confirmation dialog (`NSAlert`) — Mac user must explicitly accept each connection; silent auto-accept removed
- Session token auth — UUID token generated on pairing, verified on every subsequent command
- `protocolVersion` field on `RemoteEnvelope` — version mismatches rejected with a structured error
- `onStartError` callback on both transport classes — advertiser/browser startup failures now surfaced
- `onInvalidPacket` callback — malformed or version-mismatched packets reported instead of silently dropped
- `RemoteViewModel.applyIfChanged(_:)` — deduplicates state-sync guard blocks across keepalive and probe paths
- `CommandDispatcher` — command routing extracted from `AppState` into a standalone, unit-testable type
- `DesignTokens` enum — replaces all magic color literals across `RemoteView` and `VolumeRing`
- `VolumeCommandQueue` actor — serialises hold-loop volume sends; coalesces to latest value
- `withTaskCancellationHandler` on `sendAndWait` — continuation no longer leaks until timeout on cancellation
- `withTaskCancellationHandler` on `runOsascript` — process terminates on task cancellation; double-resume guard prevents crash
- Pipe-drain via `readabilityHandler` in `runOsascript` — prevents >64 KB output from hanging the child process
- 40 unit tests across 9 suites in `VolumeRemoteShared/Tests/`
- GitHub Actions CI workflow — builds both targets and runs `swift test`
- Architecture diagram and pairing sequence in README
- AWDL / Local Network permission troubleshooting in README
- Notarization and distribution notes in README

### Fixed
- Pairing race conditions: token set before `.paired` ack, unauthorized before token set, duplicate `.paired` handling, token mismatch logging
- Thread-safety: JSON encoder/decoder are now per-call; `pairingInFlight` guarded with `NSLock`
- `isConnected` on Mac now derived from `server.connectedPeers` directly
- Hold-loop tasks cancel superseded `volumeSet` calls — prevents unbounded in-flight accumulation
- iOS disconnect filter — spurious peer-drops from wrong peers no longer clear connection state
- osascript mute-set path — falls back correctly when HAL mute-set is unsupported
- Silent `try? server.send(...)` replaced with structured error handling
- `MediaControlRow` button symbols corrected (`pause.fill` / `play.fill`)
- `DispatchQueue.main.async` strong captures in iOS transport delegate replaced with `[weak self]`
- `SMAppService` failure handling — login-item toggle reverts on register/unregister failure

### Refactored
- `RemoteViewModel`, `RemoteControlling`, `VolumeCommandQueue` moved to `VolumeRemoteViewModel` Swift package (testable via `swift test`)
- `AppleScriptVolumeParser` extracted into `VolumeRemoteShared` as a standalone public type
- `MenuBarView` and `iOSAppState` extracted into their own source files
- `HoldButton` renamed `ContinuousButton` — name now matches the immediate-fire `LongPressGesture` semantics
- `VolumeRing` responsive via `GeometryReader` — proportional sizing instead of fixed 232 pt
- `AudioObjectPropertyAddress.output(_:)` static helper deduplicates four identical struct constructions
- `DispatchQueue.main.async` in `AppState` callbacks replaced with `Task { @MainActor }`
- Named constant for 300 ms reconnect delay; osascript injection guard comment added
