# SixFour 2.2.2 submission checklist

## Verify the source before starting a build

- [ ] In App Store Connect, open SixFour → Xcode Cloud → Workflows → Soumission Prod. Check the primary repository and start conditions before pushing a branch or tag. The last confirmed 2.2.1 archive used the former private repository and the old FreeChessApp project.
- [ ] Verify access to [the public repository](https://github.com/adouanisas/sixfour-chess). Check that the selected branch and exact commit contain 2.2.2 and all approved changes.
- [ ] Select `SixFourChess/SixFourChess.xcodeproj`, shared scheme `SixFourChess Prod`, configuration `Release Prod` and Xcode 27 or later. Verify the signing team and bundle identifier `com.adsas.sixfour`.
- [ ] Inspect the iOS Archive action and [distribution settings](https://developer.apple.com/documentation/xcode/configuring-your-xcode-cloud-workflow-s-actions). For an App Store submission use TestFlight and App Store. Check all post-actions, internal groups and notifications. The files under `SixFourChess/.xcode-cloud/workflows` are examples. Confirm the live configuration in App Store Connect.
- [ ] Under Xcode Cloud → Settings → Build Number, record the next number. The last confirmed production build was 2.2.1 (10). The local project uses build 1. [Xcode Cloud assigns its own number](https://developer.apple.com/documentation/xcode/setting-the-next-build-number-for-xcode-cloud-builds/) and increments it across builds. Check the actual number again after processing.

## Privacy and support

Use the versioned policy for the 2.2.x release line. Keep earlier policies accessible at their original paths. GitHub Pages deploys from the [site repository](https://github.com/adouanisas/six-four-chess-site). Sync changes there and check each live page before changing the store listing.

| Locale | Privacy policy |
| --- | --- |
| English | [English policy](https://adouanisas.github.io/six-four-chess-site/privacy/v2.2/) |
| French | [Politique de confidentialité](https://adouanisas.github.io/six-four-chess-site/privacy/v2.2/privacy-fr.html) |
| Italian | [Informativa sulla privacy](https://adouanisas.github.io/six-four-chess-site/privacy/v2.2/privacy-it.html) |

- [ ] Check the policy and [support URL](https://github.com/adouanisas/sixfour-chess/issues) in each storefront and in Settings. Check French and Italian for outdated links to `privacy/v2/`.
- [ ] Compare the built privacy manifest, dependencies and [App Privacy answers](https://developer.apple.com/app-store/app-privacy-details/). Verify the providers’ data retention and uses, including network metadata, before finalizing declarations. A manifest alone cannot establish what a provider retains.
- [ ] Check the published advertising, analytics and diagnostics answers. The app has no advertising SDK, account system, tracking, crash uploader or remote analytics service. Optional usage logging requires consent and only produces local debug output.

## Screenshots and final review

- [ ] Follow the [screenshot guide](../documentation/product/SCREENSHOTS.md). Verify five scenes per language in English, French and Italian. Review the 1284 × 2778 and 1206 × 2622 sets in the media manager against [Apple’s requirements](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications).
- [ ] Confirm the history shows completed games and that replay matches the newest game. Check hint text, settings and VoiceOver on a device.
- [ ] Once a release has been authorized and processed, verify the build number, product, commit and version in App Store Connect before attaching the build for review.

## Suggested review notes

SixFour supports local play against the AI without an account. Game history, replays and preferences stay on the device. Selecting Master allows SixFour to send the current board position in FEN format to Lichess Cloud Eval and, if needed, Stockfish Online for an AI move or a hint. Other difficulty levels use local evaluation. Players can decline optional usage logging and continue playing.
