# VolumeRemote

Turn your iPhone into a wireless remote for your Mac — volume, media playback, trackpad, and system shortcuts. Peer-to-peer over Apple AWDL (the same layer as AirDrop): no router, no internet, no account required.

## What it does

### Volume & Media

<p align="center">
  <img src="docs/screenshots/demo-volume.gif" width="220" alt="Volume control demo">
  &nbsp;
  <img src="docs/screenshots/remote-ember.png" width="180" alt="Remote — Ember theme">
  &nbsp;
  <img src="docs/screenshots/remote-sand.png" width="180" alt="Remote — Sand theme">
</p>

The iPhone shows a volume ring and media controls. Tapping or holding the +/− buttons adjusts Mac volume in real time; the ring gives immediate visual feedback before the server ack comes back. The media buttons (play/pause, skip, stop) hit whatever app is playing — Spotify, VLC, browser tabs, anything. A **Phone Buttons → Mac** toggle mirrors the iPhone's physical volume buttons to the Mac.

### Trackpad & Deck

<p align="center">
  <img src="docs/screenshots/demo-controls.gif" width="220" alt="Trackpad and Deck demo">
  &nbsp;
  <img src="docs/screenshots/trackpad-ember.png" width="180" alt="Trackpad tab">
  &nbsp;
  <img src="docs/screenshots/deck-sand.png" width="180" alt="Deck tab">
</p>

The **Trackpad** tab turns the iPhone screen into a wireless trackpad — two-finger scroll, long-press right-click, and a keyboard strip for typing. The **Deck** tab gives one-tap access to running apps, Mission Control, Spotlight, Screenshot, Area Shot, Lock Screen, Force Quit, and more.

### Themes

<p align="center">
  <img src="docs/screenshots/demo-arctic.gif" width="220" alt="Arctic dark theme demo">
</p>

Three built-in themes: **Arctic** (dark), **Ember** (dark/warm), **Sand** (light). A **Cute Mode** toggle switches to a pastel sticker aesthetic across all tabs.

## How it's built

The wire protocol is JSON envelopes over a MultipeerConnectivity session. Each command (`volumeAdjust`, `mediaTogglePlayPause`, etc.) carries a UUID; the Mac acks each one so the iOS side can apply optimistic updates and correct if something fails.

On the Mac, volume goes through CoreAudio HAL — `AudioObjectSetPropertyData` on the default output device. Some USB DACs don't expose the HAL volume property, so there's an osascript fallback that's slower (~80 ms) but silent about it. Media keys go through `MRMediaRemoteSendCommand` in Apple's private MediaRemote framework, loaded at runtime via `dlopen`.

Hold buttons ramp volume continuously by firing `volumeAdjust(delta:)` on a timer — the delta is applied server-side from current state each tick, so rapid commands don't drift if a packet is delayed. An actor-backed command queue serialises concurrent sends.

## Layout

```
VolumeRemoteiOS/      iPhone app — SwiftUI, RemoteViewModel, transport client
VolumeRemoteMac/      Mac menu-bar app — CommandHandler (CoreAudio + MRMediaRemote)
VolumeRemoteShared/   Wire types shared between both targets (Swift package)
```

## Requirements

- macOS 14 Sonoma+, iOS 17+
- Wi-Fi and Bluetooth enabled on both devices (AWDL needs both — no shared router required)
- Xcode 15+

## Build

Open `VolumeRemote.xcodeproj` in Xcode.

```bash
# Mac target
xcodebuild -project VolumeRemote.xcodeproj -scheme VolumeRemoteMac build

# iOS — find your device UDID first:
#   Xcode → Window → Devices and Simulators → select device → copy Identifier
#   or: xcrun xctrace list devices
xcodebuild -project VolumeRemote.xcodeproj \
  -scheme VolumeRemoteiOS \
  -destination "id=<YOUR_DEVICE_UDID>" build
```

Start the Mac app first — it advertises the MPC service. The iPhone discovers and connects automatically.

## Notes

**App Store:** The media control feature uses `MRMediaRemoteSendCommand` from Apple's private MediaRemote framework, loaded at runtime via `dlopen`. This is what allows play/pause to work against any app rather than just the registered now-playing target. Apple rejects apps that use private frameworks, so this build is sideload/TestFlight only. The volume and transport layers have no such restriction.

**Bundle IDs:** You'll need to set your own bundle identifiers and signing team in Xcode project settings before building.

## License

MIT
