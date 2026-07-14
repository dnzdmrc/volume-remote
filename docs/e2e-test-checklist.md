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
- [ ] Fresh pair: connecting shows the PIN panel on the Mac and the PIN entry screen on the iPhone
- [ ] Entering the PIN shown on the Mac pairs the device (status indicator turns green / connected state shown)
- [ ] After a successful pair, quitting and relaunching either app reconnects silently — no PIN prompt
- [ ] Entering a wrong PIN shows attempts remaining; the count decrements on each wrong attempt
- [ ] Three wrong PINs locks pairing — iPhone shows the locked state; Mac menu bar shows "PIN Locked — Tap to Reset"
- [ ] After resetting the lockout from the Mac menu bar, a new PIN pairs successfully
- [ ] Leaving the PIN unused for 60 s expires it; the next pairing attempt regenerates a fresh PIN
- [ ] "Unpair All Devices" from the Mac menu bar clears trust — the next connect requires PIN entry again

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

- [ ] Second iPhone attempting to pair while one is already connected is **rejected** — Transport enforces a one-peer policy and declines the second invitation while a peer is connected; the second phone stays disconnected and does not receive a PIN challenge
- [ ] Command with wrong session token is rejected with `Unauthorized` response — not silently dropped
- [ ] App handles a malformed JSON envelope from a misbehaving peer without crashing

---

## 9. Widget lifecycle

- [ ] Widget shows disconnected state within 60 s of the iOS app being killed (SharedState freshness cutoff — widget intents ignore stale state)
- [ ] Widget commands sent while the app is killed are discarded (staleness check in WidgetIntents.swift)
- [ ] Disconnecting during a secret rotation (mid-reconnect) does not leave the device in a broken pairing state — subsequent connect prompts PIN entry

---

## 10. Theme spot-checks

- [ ] Sand theme: media row renders with terracotta accent on the play/pause button and correct surface2 background on prev/stop/next
- [ ] Cute mode (any palette): media row circle borders render with ds.fg ink, shadow visible below each button
- [ ] VoiceOver on Remote tab: VoiceOver reads "Volume, N percent" on the ring; "Increase volume, Hold to ramp continuously" / "Decrease volume, Hold to ramp continuously" on the hold buttons; "Play" or "Pause" on the toggle button
