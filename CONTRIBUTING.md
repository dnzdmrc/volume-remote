# Contributing

Thanks for your interest. VolumeRemote is a personal portfolio project, so the bar for contributions is deliberately high — I'd rather have a small, clean codebase than a large one. That said, bug fixes, test improvements, and well-scoped features are welcome.

## Before opening a PR

- Check existing issues to avoid duplicate work.
- For anything beyond a trivial fix, open an issue first and describe what you want to change and why.

## Setup

1. Clone the repo.
2. Open `VolumeRemote.xcworkspace` in Xcode 15+.
3. Set your own bundle identifiers and development team in project settings.
4. Run the shared package tests: `swift test --package-path VolumeRemoteShared`

## Conventions

- Swift, SwiftUI, no third-party dependencies.
- New behaviour should have tests in `VolumeRemoteShared/Tests/`.
- Keep changes focused — one concern per PR.
- No force-unwraps in new code without a comment explaining why the invariant holds.

## What I'm unlikely to accept

- UI redesigns that break the existing theme system.
- Features that require a server, account, or internet connection.
- Dependencies on third-party packages.
- Changes that make the codebase harder to explain in an interview.

## Code of Conduct

See [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
