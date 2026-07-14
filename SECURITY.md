# Security Policy

## Scope

VolumeRemote is a local-network tool. It uses Apple's MultipeerConnectivity framework (AWDL) and never contacts the internet. There are no servers and no accounts. There is exactly one class of secret stored on disk: a per-device 256-bit shared secret, kept in the Keychain on **both** devices (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) and used to silently re-authenticate already-paired devices.

**Threat model:** the only realistic attacker is another device in the same physical Wi-Fi/Bluetooth environment.

**Out of scope:** physical access to either device, a compromised Keychain, or issues introduced by a modified build.

## Pairing model

The MPC transport auto-accepts invitations; authentication happens at the protocol level:

- **First pairing requires a PIN.** The Mac displays a 4-digit PIN in a floating panel. The PIN expires after 60 seconds, is single-use, and allows 3 attempts — after 3 failures pairing locks, and unlocking requires a manual reset from the Mac menu bar.
- **Trusted devices re-authenticate silently.** On success the Mac issues a per-device 256-bit shared secret. On every later connection the Mac sends a fresh 32-byte random nonce, and the device answers with `HMAC-SHA256(secret, nonce)` — a challenge-response with no PIN prompt. The secret is rotated on every successful pairing. If the HMAC doesn't verify, the Mac demands a fresh PIN pairing (`.pinResyncRequired`) rather than accepting the stale secret.
- **Every command carries a session token.** A per-session UUID token is issued on successful authentication and verified on every command before dispatch. It is in-memory only and discarded on disconnect or app restart.
- **Unauthenticated peers are dropped.** A peer that connects but fails to authenticate within ~65 seconds is kicked.

## Trust-on-first-use caveat

The `MCSession` is created with `securityIdentity: nil, encryptionPreference: .required` — all traffic is encrypted, but the key exchange itself is unauthenticated. An active nearby attacker relaying the **first** pairing could therefore capture the device secret sent in `.pinAccepted`. A rigorous fix would bind the PIN into the key exchange with a PAKE (SRP/OPAQUE-style); for a local-proximity tool this is an accepted risk. Every session after an uncompromised first pairing is protected by the HMAC challenge.

## What a paired device can do

A paired device has full keyboard and mouse injection on the Mac — cursor, clicks, typing, keyboard shortcuts, app launch/quit. That is effectively arbitrary control of the user session, and it is inherent to the feature. Only pair devices you own, and use "Unpair All Devices" in the menu bar to revoke trust.

## Privacy

The Mac shares its Wi-Fi MAC address with paired devices so they can send Wake-on-LAN packets. It is stored in the paired device's Keychain-backed trust store and is never sent anywhere else.

## Reporting a Vulnerability

If you find a security issue (e.g. a way to pair without the PIN, an HMAC or token bypass, or a command injection via osascript), please use **GitHub private vulnerability reporting**: go to the Security tab of this repository and click "Report a vulnerability". This keeps the report confidential until a fix is available. If private reporting is unavailable, contact the maintainer via the email address on the GitHub profile.

Please include:
- A description of the issue and its impact
- Steps to reproduce or a proof-of-concept
- Affected versions (commit hash or tag)

Expected response time: within a week for acknowledgement; fix timeline depends on severity.

## Known Limitations

- `MRMediaRemoteSendCommand` is a private Apple framework loaded via `dlopen`. It is not sandboxed and has broad media-control access on the Mac.
- osascript volume/mute commands run with the app's user-level privileges.
- Both `MCSession` instances are created with `encryptionPreference: .required`, so all JSON envelope traffic is encrypted at the MultipeerConnectivity layer — but see the trust-on-first-use caveat above.
