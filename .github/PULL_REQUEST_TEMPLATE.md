## What does this PR do?

<!-- One-paragraph summary of the change and why it's needed. -->

## Changes

- 
- 

## Testing

- [ ] `swift test --package-path VolumeRemoteShared` passes
- [ ] Mac app builds (`xcodebuild -scheme VolumeRemoteMac build`)
- [ ] iOS app builds (`xcodebuild -scheme VolumeRemoteiOS -sdk iphoneos build`)
- [ ] Manual test: volume ring adjusts Mac volume in real time
- [ ] Manual test: PIN panel appears on first pairing; session token validated on every command
- [ ] Manual test: silent HMAC re-auth works on reconnect (no PIN prompt for trusted device)
- [ ] Manual test: widgets display current volume/status (small + medium)
- [ ] Manual test: trackpad tab — two-finger scroll, long-press right-click
- [ ] Manual test: deck tab — system actions (Mission Control, Spotlight, Lock Screen) fire correctly
- [ ] Manual test: app-chip shortcuts trigger expected key combos on Mac

## Notes for reviewer

<!-- Anything unusual, a decision you're unsure about, or a known limitation. -->
