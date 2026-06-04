# Security Policy

## Scope

VolumeRemote is a local-network tool. It uses Apple's MultipeerConnectivity framework (AWDL) and never contacts the internet. There are no servers, no accounts, and no secrets stored on disk.

**Threat model:** the only realistic attacker is another device on the same physical Wi-Fi/Bluetooth environment. The pairing flow mitigates this: the Mac user must explicitly accept each pairing request via a system dialog, and every session uses a UUID token that is verified on every command. The token is in-memory only and discarded on app restart.

**Out of scope:** network-level packet interception between peers, physical access to either device, or issues introduced by a modified build.

## Reporting a Vulnerability

If you find a security issue (e.g. a way to pair without user confirmation, a token bypass, or a command injection via osascript), please open a GitHub issue with the label `security`. For anything sensitive, email the maintainer directly — address in the GitHub profile.

Please include:
- A description of the issue and its impact
- Steps to reproduce or a proof-of-concept
- Affected versions (commit hash or tag)

Expected response time: within a week for acknowledgement; fix timeline depends on severity.

## Known Limitations

- `MRMediaRemoteSendCommand` is a private Apple framework loaded via `dlopen`. It is not sandboxed and has broad media-control access on the Mac.
- osascript volume/mute commands run with the app's user-level privileges.
- Both `MCSession` instances are created with `encryptionPreference: .required`, so all JSON envelope traffic is encrypted at the MultipeerConnectivity layer.
