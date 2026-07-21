# Changelog

All notable changes to VolumeRemote are documented here.

## [Unreleased]

### Security
- Mutual authentication (protocol v11): the Mac now proves knowledge of the rotated shared secret via a transcript-bound server proof carried in `paired` — an impersonating peer can no longer place the iPhone in the authenticated state or overwrite its stored secret. First-pairing TOFU limitation unchanged and documented
- New `ClientPairingCoordinator` state machine on iOS fails closed on unsolicited or out-of-order handshake messages and wipes all pairing state on disconnect — partial handshake state no longer leaks into the next session
- Envelopes are validated against their command's required protocol version on both receive paths, and the send side derives the envelope version from the payload so callers cannot understamp
- Authentication-critical Mac sends (PIN challenge, pairing effects) log failures and invalidate the peer's pairing state instead of silently discarding errors
- Wake-on-LAN no longer falls back to an arbitrary stored MAC address when the display-name lookup misses
- Command authorization now binds the session token to the authenticated peer — a captured token presented by any other connected peer is rejected (#11)
- Challenge nonces are generated via CryptoKit (`SymmetricKey`), removing the silently-ignored `SecRandomCopyBytes` failure path that could produce an all-zero nonce (#11)
- Security reports route through GitHub private vulnerability reporting instead of public issues; conduct reports go to the maintainer's profile email (#13)

### Fixed
- PIN retry and secret resync no longer dead-end: a wrong PIN with attempts remaining returns the client to the challenged phase (the Mac keeps its nonce pending, so retrying in-session works), and `pinResyncRequired` now surfaces the Mac's ID so the stale shared secret is actually cleared — previously the client reset to idle, retries were silently dropped, and the drifted secret survived to fail every reconnect
- Releasing a volume hold is guaranteed to be the final write — `VolumeCommandQueue.finish(with:)` atomically supersedes any pending coalesced value, so a stale value can no longer arrive after release
- Widgets now flip to disconnected deterministically 60 s after the app stops updating shared state, instead of showing stale connected state until the 15-minute fallback; timeline state is read once per refresh
- Volume up/down failures revert the optimistic value and surface the error banner instead of being silently discarded; a successful media command clears the error banner
- Volume set/adjust no longer wait on the private MediaRemote playback query — playback state is cached and refreshed on connect, media commands, and keepalive, keeping the hold ramp responsive
- Wi-Fi MAC lookup uses `getifaddrs` instead of spawning a blocking `ifconfig` process on the pairing path
- App activate/quit return an error when no matching app is running instead of a false success ack
- Keychain trust-store writes update the in-memory cache only after persistence succeeds, and failures are logged; the Mac identity is cached in-process so it cannot drift within a run
- Darwin notification observers register through a weak token and are removed in `deinit`; `PhoneVolumeMonitor` is main-actor isolated with a cancellable debounce
- Remote trackpad/keyboard input queues are O(1), cancellable, and cleared on disconnect so stale keystrokes cannot reach a reconnected session; a delayed app-hint can no longer clear a newer hint
- `PendingCommandStore` is capped at 64 entries, reports I/O and corruption through a diagnostics hook, and recovers from corrupted files
- Diagnostics report real per-process CPU usage sampled via `proc_pid_rusage` instead of a hardcoded 0.0
- iOS app icon set restructured to the modern single-size format — build is warning-clean
- `cursorScroll` could trap on extreme or non-finite wire deltas — deltas now sanitised by `ScrollDeltaClamp` (nil on NaN/infinity, saturating clamp) (#10)
- Periodic state sync updates `isPlaying`, so playback changes made on the Mac no longer leave the phone's play/pause state stale (#12)
- Hold-to-ramp stops sending once volume reaches 0/100 instead of firing an identical `volumeSet` every 55 ms (#12)
- Remote text and key input is strictly ordered through a serial send queue — rapid typing can no longer interleave chunks on the wire (#12)
- PIN submit send failures surface immediately and the 10 s response timeout also arms on the silent HMAC re-auth path (#11)
- The private MediaRemote playback query is bounded by a 1 s timeout instead of being able to suspend volume requests indefinitely (#11)
- `VolumeCommandQueue` drop-on-error policy is explicit: values enqueued during a failing send are discarded rather than firing on a later unrelated enqueue (#12)
- App binaries report 1.1.0 via `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` build settings instead of a hardcoded 1.0 (#13)

### Added
- Golden wire-format fixtures: 34 tests pin the exact JSON encoding of every command and payload kind, so incompatible protocol refactors fail in CI
- First accessibility pass: VoiceOver labels, values, and hints on all icon-only controls (app + widgets), decorative elements hidden, Reduce Motion respected by all looping animations
- Media row shows the four showcased controls — rewind 10 s, play/pause, stop, forward 10 s — themed via `AppTheme` tokens in every skin

### Changed
- `CommandDispatcher` moved to the shared package behind seven injectable service protocols (audio, media, input, applications, diagnostics, network identity, display wake); the Mac target now provides thin OS adapters — dispatch semantics are covered by 33 unit tests with fake services and the wire format is unchanged
- `SettingsView` split into focused section files and its four TODO-flagged duplicate implementations replaced with the existing design-system components (`CutePaletteSwatch`, `cuteCard`, `MascotView`, `StickerButtonStyle`)
- README: MultipeerConnectivity transport described accurately (not AWDL-only), media-row description matches the shipped controls, cute-mode variation claim softened to match the code, complete list of identifiers to change when re-provisioning; CONTRIBUTING requires Xcode 16+; SECURITY.md documents the mutual-auth design and its first-pairing limits; E2E checklist matches the one-peer invitation policy and covers widget staleness, secret-rotation disconnects, and theme/VoiceOver spot checks
- Dead code removed: unused `DesignTokens` enum, unused timing constants, `secondsLeft`, `previewFg`, and a no-op theme conditional
- README corrected to match the code: cursor/scroll documented as unacked, hold-volume mechanism described accurately, Deck app chips described as personal-setup keyboard-shortcut triggers, layout includes the widget target and package modules, Xcode 16+ requirement, developer-signed/sideloaded distribution wording (#13)
- CI hardened: read-only token permissions, concurrency cancellation, job timeout, coverage-enabled test run with printed summary; Dependabot watches GitHub Actions (#13)
- Removed dead `ContinuousButton` and two unused `PermissionManager` methods; dropped the unused `VolumeRemoteTransport` dependency from the view-model package target (#12, #13)

## [1.1.0] — 2026-07-06

### Added
- PIN pairing (replaces the 1.0.0 `NSAlert` confirmation dialog) — MPC layer auto-accepts invitations, authentication moved to the protocol level: 4-digit PIN shown on the Mac (60 s expiry, single-use, 3 attempts then lockout with menu-bar reset), floating pairing panel, stable Mac identity (`MacIdentity`), unauthenticated peers kicked after ~65 s
- Silent re-auth for trusted devices — per-device 256-bit shared secret (rotated on every successful pairing, Keychain on both sides) answers a fresh 32-byte nonce challenge with HMAC-SHA256; `.pinResyncRequired` recovery path when secrets drift out of sync
- Trust stores — `TrustedDeviceStore` (Mac) and `PairingManager` per-Mac store (iOS), Keychain-backed with `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`; "Unpair All Devices" menu item revokes everything
- Trackpad tab — cursor movement, two-finger scroll, left/right click, text typing from the iPhone
- Deck tab — app launcher (`AppChipsGrid`), running-apps navigator with activate/quit (`AppNavigatorCard`, `DeckViewModel`), keyboard shortcuts (Mission Control, Spotlight, screenshot, lock screen, force quit, …)
- Widget extension — 6 widget types sharing state via an App Group; pending-command store queues widget taps and drains them on next connect
- TabView shell — Remote, Trackpad, Deck, Settings tabs
- `PhoneVolumeMonitor` — mirror mode maps the iPhone's physical volume buttons to Mac volume
- `SettingsView` / `SettingsViewModel` — appearance, mirror toggle, diagnostics cards backed by a `diagnosticsGet` protocol command
- Cute Mode — pastel aesthetic layer over the same component tree (`CuteComponents`, VolumeRing variants): 5 palettes × 3 dial styles × 2 fonts
- Wake-on-LAN + `wakeDisplay` — the Mac shares its Wi-Fi MAC address with paired devices; the iPhone can send a magic packet and wake the display remotely
- Mac `PermissionManager` — Accessibility permission check + request on launch
- Per-command protocol versioning — each command gates on the protocol version it needs (diagnostics v2, deck v3, `appLaunch` v4)
- `AppTheme` — `@Observable` class for dynamic theming; 3 skins (Arctic/Ember/Sand), 5 CutePalette variants, 3 dial styles, cached color tokens, typography + shape + animation tokens
- `MockRemoteController` — stub `RemoteControlling` implementation for SwiftUI Previews; lives in `VolumeRemoteiOS/Mock/`
- `Color(hex:)` initializer on `SwiftUI.Color` — hex-string extension used by AppTheme
- AppTheme injected at app root — `.environment(theme)` + `.preferredColorScheme(theme.colorScheme)` in `VolumeRemoteiOSApp`

### Changed
- Pairing state machine extracted from `AppState` into `PairingCoordinator` (shared package) — generic over the peer type, backed by a `TrustedDeviceStoring` facade, returns an explicit effect list the app executes; covered by 15 new unit tests (PIN, HMAC re-auth, lockout, resync, nonce replay, kick policy)
- `MacTransportServer.restart(after:)` — the four raw `stop()`/`start()` call sites now go through one method that delays bring-up until the old session's background teardown has had time to finish; re-entrant restarts cancel the pending start instead of double-starting
- `RemoteControlling` split into `VolumeControlling` / `MediaControlling` / `TrackpadControlling` / `SystemControlling` — view models depend on the slice they drive; the composed typealias keeps existing conformers unchanged
- Trust stores (`TrustedDeviceStore`, `PairingManager`) serve reads from an in-memory cache after first load instead of re-reading the Keychain per call; Keychain write failures are now logged at fault level instead of being silently swallowed

### Fixed
- `volumeAdjust` clamps the delta before adding it to the current volume — an authenticated client sending `Int.max` previously crashed the Mac app with an arithmetic overflow trap
- Incoming envelopes are capped at 64 KB before JSON decoding (`TransportError.oversizedPacket`) — peers that pass the MPC handshake but not protocol auth can no longer force large allocations
- MPC invitations are rejected when no pairing handler is set, instead of silently auto-accepting
- The pairing challenge nonce is consumed on success — a replayed `pinSubmit` could previously re-trigger pairing and invalidate the live session
- osascript pipe is now drained concurrently, preventing large output (>64 KB) from stalling the child process
- `appLaunch` gated at protocol v4 for version safety
- CFString passed directly to `CFNotificationCenterAddObserver`
- `PermissionManager` called from `AppState.init` — `.task` is unavailable on `Scene`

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
