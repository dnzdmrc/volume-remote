# VolumeRemote

[![Build](https://github.com/dnzdmrc/volume-remote/actions/workflows/build.yml/badge.svg)](https://github.com/dnzdmrc/volume-remote/actions/workflows/build.yml)
![Swift](https://img.shields.io/badge/Swift-5.9-orange?logo=swift)
![iOS](https://img.shields.io/badge/iOS-17%2B-blue?logo=apple)
![macOS](https://img.shields.io/badge/macOS-14%2B-blue?logo=apple)
![License](https://img.shields.io/badge/license-MIT-green)

Turn your iPhone into a wireless remote for your Mac — volume, media playback, trackpad, and system shortcuts. Uses MultipeerConnectivity for peer-to-peer communication: no router, no internet, no account required. MPC selects from available nearby transports (peer-to-peer Wi-Fi / AWDL, infrastructure Wi-Fi, Bluetooth) depending on what is available; in practice, enabling both Wi-Fi and Bluetooth gives the best range and reliability.

## What it does

### Volume & Media

<p align="center">
  <img src="docs/screenshots/demo-volume.gif" width="170" alt="Volume control demo">
  &nbsp;
  <img src="docs/screenshots/remote-ember.png" width="170" alt="Remote — Ember theme">
  &nbsp;
  <img src="docs/screenshots/remote-sand.png" width="170" alt="Remote — Sand theme">
</p>

The iPhone shows a volume ring and media controls. Tapping or holding the +/− buttons adjusts Mac volume in real time; the ring gives immediate visual feedback before the server ack comes back. The media row shows four controls — **previous** (rewind 10 s), **play/pause**, **stop**, and **next** (forward 10 s) — hitting whatever app is playing: Spotify, VLC, browser tabs, anything. A **Phone Buttons → Mac** toggle mirrors the iPhone's physical volume buttons to the Mac.

### Trackpad & Deck

<p align="center">
  <img src="docs/screenshots/demo-controls.gif" width="170" alt="Trackpad and Deck demo">
  &nbsp;
  <img src="docs/screenshots/trackpad-ember.png" width="170" alt="Trackpad tab">
  &nbsp;
  <img src="docs/screenshots/deck-sand.png" width="170" alt="Deck tab">
</p>

The **Trackpad** tab turns the iPhone screen into a wireless trackpad — two-finger scroll, long-press right-click, and a keyboard strip for typing. The **Deck** tab gives one-tap access to system actions (Mission Control, Spotlight, Screenshot, Area Shot, Lock Screen, Force Quit) and one-tap keyboard-shortcut triggers for streaming apps (mapped in code as ⌘-digit keystrokes matching the maintainer's browser shortcuts — personal-setup specific).

> **Note:** The app-chip shortcuts in Deck post hardcoded keyboard shortcuts rather than launching apps by name. They work out of the box only if your browser tabs match the maintainer's layout. To use them for different apps, update `CommandHandler.appLaunch` with your own key codes.

### Design & Themes

The visual layer was built as deliberate practice in SwiftUI design and UI craft — an attempt to go beyond a functional prototype and ship something that felt polished and intentional. The goal: explore how far a pure SwiftUI design system can stretch without third-party libraries.

**Three base themes, each with a distinct mood:**

<p align="center">
  <img src="docs/screenshots/demo-arctic.gif" width="170" alt="Arctic in action">
  &nbsp;
  <img src="docs/screenshots/remote-arctic.png" width="170" alt="Arctic — dark">
  &nbsp;
  <img src="docs/screenshots/remote-ember.png" width="170" alt="Ember — dark warm">
  &nbsp;
  <img src="docs/screenshots/remote-sand.png" width="170" alt="Sand — light">
</p>

| Theme | Background | Accent | Feel |
|-------|-----------|--------|------|
| **Arctic** | Near-black `#1C1C1E` | Cool white | Minimal, focused |
| **Ember** | Deep `#1A1208` | Amber `#D4860A` | Warm, energetic |
| **Sand** | Cream `#F5EFE6` | Terracotta `#B85C38` | Light, calm |

Colors are driven by a single `AppTheme` environment value. Tokens flow through `@Environment(AppTheme.self)` so theme changes propagate to the whole tree from one place.

---

**Cute Mode** is a parallel aesthetic layer: pastel palette, sticker iconography, rounded pills, and micro-copy rewrites ("use my buttons ♡"). It unlocks its own customisation panel with **5 palettes × 3 dial styles × 2 fonts**, giving 30 visual combinations.

*Palettes:*

<p align="center">
  <img src="docs/screenshots/cute-peony.png" width="130" alt="Peony">
  &nbsp;
  <img src="docs/screenshots/cute-butter.png" width="130" alt="Butter">
  &nbsp;
  <img src="docs/screenshots/cute-matcha.png" width="130" alt="Matcha">
  &nbsp;
  <img src="docs/screenshots/cute-periwinkle.png" width="130" alt="Periwinkle">
  &nbsp;
  <img src="docs/screenshots/cute-espresso.png" width="130" alt="Espresso">
</p>
<p align="center"><em>Peony &nbsp;·&nbsp; Butter &nbsp;·&nbsp; Matcha &nbsp;·&nbsp; Periwinkle &nbsp;·&nbsp; Espresso</em></p>

*Dial styles:*

<p align="center">
  <img src="docs/screenshots/cute-dial-ring.png" width="170" alt="Ring dial">
  &nbsp;
  <img src="docs/screenshots/cute-dial-flower.png" width="170" alt="Flower dial">
  &nbsp;
  <img src="docs/screenshots/cute-dial-jar.png" width="170" alt="Jar dial">
</p>
<p align="center"><em>Ring &nbsp;·&nbsp; Flower &nbsp;·&nbsp; Jar</em></p>

<p align="center">
  <img src="docs/screenshots/cute-settings.png" width="170" alt="Cute Mode settings panel">
  &nbsp;
  <img src="docs/screenshots/settings-themes.png" width="170" alt="Theme picker">
</p>

The design exercise was understanding how far a SwiftUI component tree can flex. Cute Mode shares core views and state with standard mode; each view conditionally renders alternate components, assets, or copy strings based on the active theme — so there is no fully separate tree, but there are meaningful conditional branches throughout.

## How it's built

The wire protocol is JSON envelopes over a MultipeerConnectivity session. Each command (`volumeAdjust`, `mediaTogglePlayPause`, etc.) carries a UUID; the Mac acks most commands so the iOS side can apply optimistic updates and resync with ground truth on failure. Cursor-movement and cursor-scroll commands are fire-and-forget (no ack returned) for latency reasons.

On the Mac, volume goes through CoreAudio HAL — `AudioObjectSetPropertyData` on the default output device. Some USB DACs don't expose the HAL volume property, so there's an osascript fallback that's slower (~80 ms) but silent about it. Media keys go through `MRMediaRemoteSendCommand` in Apple's private MediaRemote framework, loaded at runtime via `dlopen`.

Hold buttons ramp volume continuously via optimistic local increments: `RemoteViewModel.beginHoldVolume` updates the ring immediately each tick and coalesces those updates into `volumeSet` calls dispatched through an actor-backed command queue. A concurrent ground-truth fetch runs at hold start; if the Mac's actual volume diverges by more than 5 units (e.g. the user also moved the Mac keyboard) the ring snaps to ground truth before the fast loop continues.

The whole project has zero third-party dependencies — transport, crypto (CryptoKit HMAC + Keychain), UI, and widgets are all built on Apple frameworks alone.

## Architecture

```
┌─────────────────────────────────────────────────────────────────────────┐
│  iPhone (VolumeRemoteiOS)          Mac (VolumeRemoteMac)                │
│                                                                          │
│  RemoteViewModel ──► iOSTransportClient ◄──AWDL──► MacTransportServer  │
│        │                                                   │            │
│        │ optimistic UI update              CommandDispatcher            │
│        │                                        │                       │
│        │                               ┌────────┴────────┐             │
│        │                          CoreAudio HAL    MRMediaRemote        │
│        │                          (volume/mute)  (play/pause/skip)      │
│        │                                                                 │
│        └─◄── ack envelope (lets UI resync with ground truth; media toggles revert on error)        │
└─────────────────────────────────────────────────────────────────────────┘
```

**Pairing & session-token flow:**

The MPC transport auto-accepts invitations — authentication happens at the protocol level, via a PIN challenge. First pairing:

```
iOS                                        Mac
 │  MPC invite ──────────────────────────► │  MPC layer auto-accepts
 │  .pinChallenge(nonce, macID) ◄────────  │  32-byte random nonce; shows 4-digit
 │                                         │  PIN panel (60 s expiry, 3 attempts)
 │  user types the PIN shown on the Mac    │
 │  .pinSubmit(pin, deviceID) ───────────► │  validates PIN (single-use)
 │  .macInfo(wifiMAC, macID) ◄───────────  │
 │  .pinAccepted(deviceSecret) ◄─────────  │  fresh 256-bit shared secret
 │  .paired(token, serverProof) ◄────────  │  server proves knowledge of secret
 │  iOS verifies serverProof              │  (see mutual auth below)
 │  (all commands carry token T) ─────────►│  CommandDispatcher validates T
```

Once trusted, reconnects are silent — no PIN:

```
iOS                                        Mac
 │  MPC invite ──────────────────────────► │  MPC layer auto-accepts
 │  .pinChallenge(nonce, macID) ◄────────  │  fresh 32-byte nonce
 │  .pinSubmit("", HMAC(secret, nonce)) ──►│  verifies HMAC-SHA256 against the
 │  .macInfo / .pinAccepted              ◄──│  stored secret; rotates it
 │  .paired(token, serverProof) ◄────────  │  proof binds nonce + identities
 │  iOS verifies serverProof + stores     │
```

**Mutual authentication (v11+):** after verifying the PIN or HMAC, the Mac sends a server proof in the `paired` envelope: `HMAC-SHA256(rotatedSecret, "server-proof" ‖ SHA-256(nonce ‖ deviceID ‖ macID ‖ protocolVersion))`. The transcript hash binds both device identities and the challenge nonce so a proof from a previous session cannot be replayed. iOS verifies the proof via `ClientPairingCoordinator` before persisting the rotated secret in the Keychain; a bad proof resets the handshake.

**Session token:** per-session UUID token, in-memory only, discarded on disconnect or app restart. The Mac compares it with fixed-length `SHA256` digest equality rather than direct string comparison to avoid timing side-channels. Device trust persists: every successful pairing issues a fresh 256-bit shared secret, stored in the Keychain on both devices (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) and used for the silent HMAC-SHA256 challenge-response on the next connect. A PIN is only needed for the first pairing, after "Unpair All Devices", after a PIN lockout, or when secrets drift out of sync (the Mac replies `.pinResyncRequired` and iOS falls back to PIN entry). A wrong PIN returns `.pinRejected(attemptsRemaining)`; three failures lock pairing (`.pinLocked`) until it is reset from the Mac menu bar. Peers that fail to authenticate within ~65 s are kicked. `pairingInFlight` is guarded with `NSLock` so simultaneous invitations from two peers can't race.

## Layout

```
VolumeRemoteiOS/        iPhone app — SwiftUI, RemoteViewModel, transport client
VolumeRemoteMac/        Mac menu-bar app — CommandHandler (CoreAudio + MRMediaRemote)
VolumeRemoteWidgets/    iOS WidgetKit extension (small/medium volume + status widgets)
VolumeRemoteShared/     Swift package with three modules:
  VolumeRemoteShared    Wire types (commands, acks, envelope)
  VolumeRemoteTransport MPC session management (iOS client + Mac server)
  VolumeRemoteViewModel iOS-side state machine (RemoteViewModel, actor command queue)
```

## Requirements

- macOS 14 Sonoma+, iOS 17+
- Wi-Fi and Bluetooth enabled on both devices (AWDL needs both — no shared router required)
- Xcode 16+ (Swift Testing framework used in the shared package test suite)

## Build

Open `VolumeRemote.xcworkspace` in Xcode (use the workspace, not the `.xcodeproj` — the workspace includes the local Swift package).

```bash
# Mac target
xcodebuild -workspace VolumeRemote.xcworkspace -scheme VolumeRemoteMac build

# iOS — find your device UDID first:
#   Xcode → Window → Devices and Simulators → select device → copy Identifier
#   or: xcrun xctrace list devices
xcodebuild -workspace VolumeRemote.xcworkspace \
  -scheme VolumeRemoteiOS \
  -destination "id=<YOUR_DEVICE_UDID>" build
```

Start the Mac app first — it advertises the MPC service. The iPhone discovers and connects automatically.

For a full manual-test walkthrough (pairing, volume, trackpad, widgets, deck, silent re-auth), see [`docs/e2e-test-checklist.md`](docs/e2e-test-checklist.md).

## Troubleshooting

### iPhone and Mac can't find each other

MultipeerConnectivity chooses among available nearby transports. AWDL (the peer-to-peer Wi-Fi / AirDrop layer) is the typical path and gives the best range, but MPC can also fall back to infrastructure Wi-Fi or Bluetooth. For the most reliable connection, enable both Wi-Fi and Bluetooth on both devices.

| Symptom | Fix |
|---------|-----|
| Mac never appears in the iPhone scan | Enable Bluetooth on Mac; check Wi-Fi is on (not Ethernet-only mode) |
| "Nearby devices" permission denied on Mac | System Settings → Privacy & Security → Local Network → enable VolumeRemote |
| Connection drops immediately | Toggling Airplane Mode off and back on can reset a stuck radio state |
| App appears in menu bar but won't pair | Check the menu bar: if it shows "PIN Locked — Tap to Reset" (3 wrong attempts), reset it there. The PIN expires after 60 s — "Generate Pairing PIN" issues a fresh one. "Unpair All Devices" clears the trust store for a clean re-pair |

### Local Network permission (macOS)

macOS 14+ requires explicit permission for apps that use the local network (MultipeerConnectivity counts). On first launch a system dialog appears. If you dismissed it without allowing:

```
System Settings → Privacy & Security → Local Network → toggle VolumeRemote ON
```

If the toggle is missing, the app hasn't requested the permission yet — run it once and the dialog will appear.

## Notes

**App Store:** The media control feature uses `MRMediaRemoteSendCommand` from Apple's private MediaRemote framework, loaded at runtime via `dlopen`. This is what allows play/pause to work against any app rather than just the registered now-playing target. Apple rejects apps that use private frameworks, so this build is developer-signed/sideloaded (not App Store distributable). TestFlight distribution may also be blocked at review for the same reason. The volume and transport layers have no such restriction.

**Bundle IDs:** You'll need to set your own bundle identifiers and signing team before building. All of the following must be changed together and kept consistent:
- `com.volumeremote.VolumeRemoteiOS` — iOS app bundle ID (Xcode build settings)
- `com.volumeremote.VolumeRemoteMac` — Mac app bundle ID (Xcode build settings)
- `com.volumeremote.VolumeRemoteiOS.VolumeRemoteWidgets` — Widget extension bundle ID (Xcode build settings)
- `group.com.volumeremote.shared` — App Group ID used in `VolumeRemoteiOS/VolumeRemoteiOS.entitlements`, `VolumeRemoteWidgets/VolumeRemoteWidgets.entitlements`, and `SharedState.appGroupID` in `VolumeRemoteShared/Sources/VolumeRemoteShared/SharedState.swift`

If any of these get out of sync, the widget will not be able to read state written by the app.

**Notarization:** This project is sideload/developer-signed, not notarized. If you want to distribute outside Xcode/TestFlight:

1. In Xcode, set a development team and enable automatic signing.
2. Archive: `Product → Archive`.
3. In the Organizer, choose **Distribute App → Developer ID** and follow the notarization workflow. Apple's notarization service scans the binary and staples a ticket.
4. The `MRMediaRemoteSendCommand` usage (private framework via `dlopen`) will not block notarization — notarization checks for malware, not API policy — but it will block App Store submission.
5. For ad-hoc distribution without notarization, Gatekeeper will warn end users on first launch. They can allow it via System Settings → Privacy & Security → open anyway, or you can skip Gatekeeper for your own machine with `xattr -d com.apple.quarantine VolumeRemoteMac.app`.

## License

MIT
