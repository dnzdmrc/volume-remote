# Manual E2E Test Checklist

Run this before tagging a release or making the repo public after significant changes.

## Setup

- [ ] Mac app running (menu bar icon visible)
- [ ] iPhone app open in foreground
- [ ] Wi-Fi and Bluetooth enabled on both devices
- [ ] Local Network permission granted on Mac (System Settings → Privacy & Security → Local Network)

---

## 1. Pairing

- [ ] iPhone discovers the Mac automatically (no manual IP entry)
- [ ] Tapping the Mac name shows a pairing dialog on the Mac
- [ ] Accepting the dialog connects the iPhone (status indicator turns green / connected state shown)
- [ ] Declining the dialog leaves the iPhone in disconnected state
- [ ] After pairing, quitting and relaunching the Mac app requires a new pairing handshake

---

## 2. Volume ring

- [ ] Volume ring shows the current Mac volume on connect
- [ ] Tapping **+** raises Mac volume by 1 step; ring updates immediately (optimistic), then confirms on ack
- [ ] Tapping **−** lowers Mac volume by 1 step
- [ ] Volume clamps at 100 — tapping **+** at max has no effect
- [ ] Volume clamps at 0 — tapping **−** at min has no effect
- [ ] Ring reflects an external volume change (e.g. Mac keyboard key) within the keepalive cycle (~4 s)

---

## 3. Hold ramp (continuous volume)

- [ ] Holding **+** ramps volume upward continuously
- [ ] Releasing **+** stops the ramp immediately
- [ ] Holding **−** ramps volume downward continuously
- [ ] Ramp stops at 0 / 100 clamp — doesn't overshoot
- [ ] Starting a second hold before releasing the first cancels the first ramp (no dual ramp)

---

## 4. Media controls

- [ ] **Play/Pause** button toggles playback in Spotify / VLC / Safari (whichever is the active now-playing app)
- [ ] **Skip forward** button advances to next track
- [ ] **Skip backward** button returns to previous track
- [ ] `isPlaying` indicator on the ring reflects actual playback state (synced via `MRMediaRemoteGetNowPlayingApplicationIsPlaying`)

---

## 5. Mute

- [ ] Mute toggle mutes Mac system audio
- [ ] Mute toggle unmutes Mac system audio
- [ ] Mute state is shown correctly on the iPhone after connect
- [ ] Mute works on a USB DAC (osascript fallback path — verify no error is thrown)

---

## 6. Reconnect

- [ ] Killing the Mac app and relaunching it makes the iPhone show disconnected state within a few seconds
- [ ] Relaunching the Mac app allows a fresh pair — no stale session token carried over
- [ ] Backgrounding the iPhone app and returning reconnects (or prompts for new pair) without crashing
- [ ] Toggling Airplane Mode off/on on the iPhone recovers the connection after a new pair

---

## 7. macOS login item

- [ ] Enabling "Launch at Login" in the Mac app menu bar registers the app as a login item
- [ ] Disabling it removes the login item
- [ ] If `SMAppService.register()` fails (e.g. permissions), the toggle reverts to its previous state and does not oscillate

---

## 8. Edge cases

- [ ] Second iPhone attempting to pair while one is already connected sees the dialog on the Mac (not silently accepted or silently rejected)
- [ ] Command with wrong session token is rejected with `Unauthorized` response — not silently dropped
- [ ] App handles a malformed JSON envelope from a misbehaving peer without crashing
