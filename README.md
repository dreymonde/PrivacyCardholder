# Privacy Cardholder

> [!IMPORTANT]
> **This code is public for transparency and security auditing, not for reuse.**
>
> Privacy Cardholder is licensed under the [GNU General Public License v3.0 only](LICENSE). Anyone who distributes this app, a modified version of it, or any app that contains any part of this code must publish that app's complete source code under the GPLv3 as well. Using this code, or any part of it, in a closed-source app that is published or distributed is prohibited.
>
> An app that uses this code without meeting the licence infringes the author's copyright. Such apps are reported to Apple through its [App Store content dispute process](https://www.apple.com/legal/intellectual-property/dispute-forms/app-store/). There is well-established precedent of Apple removing GPL-violating apps from the App Store once their copyright holder reports them. Other stores get the same reports.
>
> The project does not accept outside contributions. See [CONTRIBUTING.md](CONTRIBUTING.md).

Privacy Cardholder keeps ID documents, passports and payment cards on your iPhone, encrypted on the device. It has no accounts, no analytics, no tracking and no network connections of its own, and your cards are not in iCloud or in backups.

Website: [privacycardholder.org](https://privacycardholder.org)

The app is in testing on TestFlight. It is not on the App Store yet.

<p align="center">
  <img src="Docs/Screenshots/wallet.png" width="180" alt="The wallet">
  <img src="Docs/Screenshots/identity-card.png" width="180" alt="An identity card opened in the wallet">
  <img src="Docs/Screenshots/scan.png" width="180" alt="Scanning a payment card">
  <img src="Docs/Screenshots/security.png" width="180" alt="The Security Overview">
</p>

## How it protects your cards

- [Security, Simplified](Docs/SecuritySimplified.md): a plain-language overview.
- [Security.md](Docs/Security.md): the implementation, including its [Known Gaps](Docs/Security.md#known-gaps).
- [Transfer.md](Docs/Transfer.md): how cards move from one iPhone to another.

## Builds

- Every TestFlight and App Store build of Privacy Cardholder is made from this repository, and only from this repository. Each build has a tag, `build-<number>`, that marks the exact source it was built from. Builds older than this repository have no tag.
- This repository always holds all the code that every published build is made from. That commitment is absolute.
- `development` holds the latest code. Once the app is on the App Store, `main` points at its latest version.
- This repository's history is never rewritten: no force-pushes and no deleted tags.
- A step-by-step guide to reproducing a build from its tag is being worked on. Reproducing an iOS build is complicated and time-consuming, so the process isn't formalized yet.

## Building from source

Requires Xcode 26 and an iPhone or simulator with iOS 18 or later. The Xcode project still carries the app's working name, IDWallet.

1. Open `IDWallet.xcodeproj` and select the `IDWallet` scheme.
2. To run on an iPhone, choose your own team under Signing & Capabilities.
3. Build and run. Swift packages are fetched at the versions pinned in `Package.resolved`.

The snapshot tests' reference images aren't kept in this repository (see `.gitignore`). The first run of the `Snapshots` test plan records them, on an iPhone 17 Pro simulator with iOS 26.5.

## Reporting a security issue

Report it privately, as described in [SECURITY.md](SECURITY.md). Don't open a public issue.

## Licence

Privacy Cardholder is licensed under the [GNU General Public License v3.0 only](LICENSE) (`GPL-3.0-only`): later versions of the licence don't apply. The card network logos are their owners' trademarks and are not covered by that licence; see [NOTICE](NOTICE). The Swift packages the app uses keep their own licences, in [IDWallet/Licenses](IDWallet/Licenses).
