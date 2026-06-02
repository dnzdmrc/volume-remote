# VolumeRemote

Turn your iPhone into a wireless remote for Mac volume and media playback — no router, no pairing UI, no companion app to install separately.

<p align="center">
  <img src="docs/screenshots/demo.gif" width="250" alt="Demo">
</p>

<p align="center">
  <img src="docs/screenshots/remote-ember.png" width="180" alt="Remote — Ember">
  <img src="docs/screenshots/remote-sand.png" width="180" alt="Remote — Sand">
  <img src="docs/screenshots/trackpad-ember.png" width="180" alt="Trackpad">
  <img src="docs/screenshots/deck-sand.png" width="180" alt="Deck">
</p>

## What it does

The iPhone shows a volume ring and media controls. Tapping or holding adjusts Mac volume in real time; the media buttons hit whatever's playing in any app. Communication is peer-to-peer over Apple AWDL (same layer as AirDrop) so it works with Wi-Fi off, on a hotspot, or with no shared network at all. Both devices connect automatically when the apps are open.

## How it's built

The wire protocol is JSON envelopes over a MultipeerConnectivity session. Each command (`volumeAdjust`, `mediaTogglePlayPause`, etc.) carries a UUID; the Mac acks each one so the iOS side can apply optimistic updates and correct if something fails.

On the Mac, volume goes through CoreAudio HAL — `AudioObjectSetPropertyData` on the default output device. Some USB DACs don't expose the HAL volume property, so there's an osascript fallback that's slower (~80 ms) but silent about it. Media keys go through `MRMediaRemoteSendCommand` in Apple's private MediaRemote framework, loaded at runtime via `dlopen`.

The iOS volume ring gives immediate visual feedback before the ack comes back. Hold buttons ramp volume continuously by firing `volumeAdjust(delta:)` on a timer — the delta is applied server-side from current state each tick, so rapid commands don't drift if a packet is delayed.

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

**App Store:** The media control feature uses `MRMediaRemoteSendCommand` from Apple's private MediaRemote framework, loaded at runtime via `dlopen`. This is what allows play/pause to work against any app (Spotify, VLC, browser tabs, etc.) rather than just the app currently registered as the system now-playing target. Apple rejects apps that use private frameworks, so this build is sideload/TestFlight only. The volume and transport layers have no such restriction.

**Bundle IDs:** You'll need to set your own bundle identifiers and signing team in the Xcode project settings before building.

## License

MIT
