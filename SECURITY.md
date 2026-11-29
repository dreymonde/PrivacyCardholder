# Security Policy

## Reporting a vulnerability

Report it privately through GitHub: [Report a vulnerability](https://github.com/dreymonde/PrivacyCardholder/security/advisories/new). Please don't open a public issue, discussion or pull request about it.

Include what you can:

- what an attacker can do, and what they need first (the iPhone itself, the iPhone unlocked, a backup, another app on the same iPhone);
- the steps to reproduce it, and the app version and build (Settings, at the bottom);
- the iOS version and the iPhone model.

## What happens next

Privacy Cardholder is made by one developer, so these times are the ones that can be kept:

- **Within 7 days:** a first reply.
- **Within 30 days:** a fix, as a rule.
- **Within 90 days:** public disclosure, even if the fix is not out yet.

There is no bug bounty. Reporters are credited in the advisory unless they ask not to be.

## How fixes are disclosed

- A fix for a weakness that isn't public yet is held privately and published here together with the build that contains it. That build goes to TestFlight and App Review straight away.
- Every security fix gets a GitHub Security Advisory in this repository once the build with the fix is available. It says what was wrong, who could exploit it, which builds were affected and which build fixes it.
- Known weaknesses that aren't fixed yet are listed under [Known Gaps](Docs/Security.md#known-gaps) in `Docs/Security.md`.

## Scope

This policy covers the code in this repository: how the app encrypts, locks, stores, scans, exports and transfers cards. A weakness in iOS or in Apple's hardware belongs to Apple: [Apple Security Research](https://security.apple.com).

## Supported versions

The latest TestFlight build. Once the app is on the App Store, its latest version too.
