# WallRio macOS: App Store, Purchases, and Notifications

## Current status

- The desktop UI uses the default 2026 icon. Rewards entry points are hidden on macOS, and desktop unlocks open the App Store paywall rather than reward ads.
- macOS uses the existing Apple RevenueCat purchase/restore implementation, not Android Billing. iOS and Android product IDs and purchase paths are unchanged.
- Apple sign-in links RevenueCat to the Firebase user ID. The same WallRio account can receive the same `pro` entitlement on iPhone, iPad and Mac. Sign-out detaches that RevenueCat identity. Store restores remain available with the same Apple Account, without requiring a WallRio sign-in.
- Apple customer-info updates refresh access live, and returning to the foreground refreshes entitlements and storefront products. Mac premium previews use thumbnails until Pro is active; fullscreen, apply and Downloads actions are gated.
- Mac prices are the exact App Store `priceString` returned through RevenueCat, not hardcoded USD or prices converted using the device locale. A US App Store/sandbox storefront returns USD even if macOS is set to another region.
- macOS reuses the existing public Apple RevenueCat SDK key (`REVENUECAT_IOS_API_KEY`). A successful local build is not proof that App Store purchases or remote notifications work.
- macOS push entitlements and foreground notification presentation are configured. Real delivery still needs a matching signed Apple App ID, provisioning, and Firebase APNs credentials.

## 1. Choose the App Store record

You do **not** need a separate app listing. Apple supports adding macOS to the existing iPhone/iPad app record as a universal purchase. This is the recommended route if Pro should be shared across Apple devices.

The checked-in macOS and iOS bundle identifiers are both `com.shadowteam.wallrio`. Confirm this matches the live App Store record before uploading.

Before release, verify both directions in StoreKit sandbox: buy on iPhone, restore on Mac, then buy with a separate test account on Mac and restore on iPhone/iPad. Use the same App Store account for each pair. Also test the same WallRio sign-in on both devices, an expired/revoked entitlement, a canceled purchase that leaves content locked, and non-US sandbox storefronts. These checks require signed builds and the live App Store Connect/RevenueCat configuration; local tests alone cannot certify them.

1. In App Store Connect, open the existing WallRio app.
2. Select **Add Platform > macOS**.
3. Complete the macOS version's description, promotional text, screenshots, pricing/availability, privacy, and review information. A macOS build is reviewed separately even though it belongs to the same app record.
4. Keep the macOS bundle ID equal to the existing iOS bundle ID. Upload from the separate macOS Runner target.
5. Reuse the existing Apple products where appropriate. Do not create duplicate subscriptions simply to add another platform.

Once Apple approves at least two platform versions, universal purchase cannot be undone by removing an individual platform. Separately published app records cannot later be merged.

A separate record is appropriate only if you intentionally want an independent Mac product/listing. It needs its own unique bundle ID, Firebase Apple app, RevenueCat app configuration, and products. This change has **not** switched WallRio to a separate record.

Reference: [Apple: Add platforms](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-platforms/).

## 2. Prepare Apple agreements and signing

1. Ensure the Apple Developer membership is active.
2. In App Store Connect, complete the Paid Apps agreement, banking, and tax requirements.
3. Open `macos/Runner.xcworkspace` in Xcode. Select the Runner target and your development team.
4. Confirm the bundle ID and automatic signing. Add **In-App Purchase** and **Push Notifications** capabilities for the macOS target. Do not edit the iOS target.
5. In Certificates, Identifiers & Profiles, confirm Push Notifications is enabled on the matching App ID. Refresh macOS development/distribution provisioning as required.
6. Debug uses `com.apple.developer.aps-environment=development`; Release uses `production`. Ensure the signed provisioning profile permits these entitlements.
7. Keep App Sandbox enabled for the Mac App Store release. Test wallpaper application, downloads, and permissions using the sandboxed release too; the debug build is not sandboxed.

Do not paste `.p8` private keys, account passwords, or App Store Connect API private keys into Dart defines or source control.

## 3. Configure Apple products

For universal purchase, inspect your existing iOS products first:

| Plan | Existing iOS product ID | Product type / period |
| --- | --- | --- |
| Monthly | `com.wallrio.ios.monthly_28` | Auto-renewable subscription / 1 month |
| Quarterly | `com.wallrio.ios.quaterly_84` | Auto-renewable subscription / 3 months |
| Yearly | `com.wallrio.ios.yearly_365` | Auto-renewable subscription / 1 year |
| Lifetime | `com.wallrio.ios.lifetime_pro` | Non-consumable / one-time |

These are code identifiers, not verification of your App Store Connect catalog. Preserve the existing spelling, including `quaterly`, when reusing products. Apple's subscription periods are calendar months/years, not literally 28/84/365 days.

1. Verify the three subscriptions belong to the appropriate subscription group and have the periods above.
2. Complete prices, territories, localization, review screenshots, and review notes for every product.
3. Verify Lifetime is a non-consumable, not a consumable or auto-renewing plan.
4. Confirm availability and review status; missing product metadata can prevent products from loading.
5. Do **not** create separate Mac products. In a universal-purchase record, the existing products are shared with macOS, and a duplicate subscription could double-bill someone already subscribed on iPhone.

## 4. Configure RevenueCat

1. Use the existing RevenueCat project and the existing App Store app configuration (same bundle ID). No new RevenueCat app is needed for macOS.
2. Follow RevenueCat's current App Store credential setup. Upload required private credentials directly to RevenueCat, not into the repository.
3. Confirm the four Apple products are attached to the **`pro`** entitlement. The implementation grants access from this entitlement, not merely from a successful payment.
4. The current app loads explicit product IDs with `getProducts`, so an offering alone does not replace matching product IDs.
5. macOS reuses `REVENUECAT_IOS_API_KEY` (the public `appl_` key) from `dart_defines.json`. A `test_` Test Store key does not load real App Store products.
6. Check RevenueCat's restore/transfer behavior for anonymous customers. Signing into WallRio is not a RevenueCat `logIn`, so Pro follows the Apple Account via **Restore Purchases**, not the WallRio account.
7. Android purchases do not currently grant access on Apple devices. Android uses Google Play Billing directly, with RevenueCat in observe-only shadow mode. Cross-store access requires account-linked entitlement synchronization; it is not implemented here. Do not direct existing subscribers to buy a duplicate subscription as a workaround.

Reference: [RevenueCat: macOS](https://www.revenuecat.com/docs/getting-started/installation/macos).

## 5. Build settings

No extra defines are needed; macOS uses the same `dart_defines.json` as iOS.

```sh
flutter run -d macos --debug --dart-define-from-file=dart_defines.json
flutter build macos --release --dart-define-from-file=dart_defines.json
```

Dart defines are compiled into the app; changing them requires a restart or rebuild, not just a hot reload.

## 6. Test purchases before submission

1. Create a Sandbox tester in App Store Connect. Use Apple's current macOS sandbox sign-in/purchase prompts; do not use a real paid purchase to test development builds.
2. Run a correctly signed macOS development build with the public SDK key and matching product IDs. Product metadata may take time to propagate.
3. Verify all four localized prices load. If unavailable, check bundle ID, signing, SDK key, product IDs, product status, agreements, and store connectivity.
4. Test each subscription and Lifetime, successful payment, cancellation, interrupted/pending purchases, and offline failure. No entitlement should be granted just because the purchase sheet opened.
5. Verify the `pro` entitlement in RevenueCat after purchase; confirm the desktop becomes Pro and premium actions work.
6. Test **Restore Purchases** after reinstalling and on another Mac with the purchasing Apple Account. Confirm no-purchase accounts stay free.
7. Verify subscriptions expire correctly and Lifetime does not expire. Test refund/revocation and refreshing access on a subsequent launch.
8. For universal purchase, restore an existing iOS purchase on macOS and vice versa using sandbox accounts. Verify Apple and RevenueCat transfer settings rather than assuming cross-device access.
9. Check **Manage Subscription**, Terms of Use, and Privacy Policy links. Confirm renewal disclosures match the actual store periods and any introductory offers. This Mac paywall does not advertise a trial or display fabricated prices.
10. Validate the sandboxed release build and upload a macOS build with Xcode Organizer/Transporter. Attach any first-time IAP products that require review with the app submission and supply review instructions.

Mocked unit tests verify UI and product categorization only. They do not certify Apple payments, cancellation, refund handling, or cross-device restore.

## 7. Configure and test macOS notifications

macOS supports the same FCM notification topics (`all` and `new_walls`) and link payload as the mobile app, but delivery is **not identical** to Android or iOS. macOS uses APNs, Notification Center, its own permission settings, and Focus rules. The app exits when its last window is closed, so treat that case as terminated, not background.

1. Verify the Firebase macOS options belong to the matching bundle ID and Firebase project.
2. In Firebase Console > Project Settings > Cloud Messaging, configure an APNs authentication key/certificate for the Apple app/team as required. Upload the private key directly in Firebase Console.
3. Verify signed push entitlements on the built Mac app:

   ```sh
   codesign -d --entitlements :- build/macos/Build/Products/Debug/wallrio.app
   ```

4. Launch the rebuilt app and allow notifications. If denied, use System Settings > Notifications > WallRio to enable them; repeated requests cannot override a denial. Also check Focus and notification style.
5. Confirm APNs registration succeeds and the logs report macOS topics subscribed. The code waits for APNs rather than subscribing immediately with a missing token, and retries on an FCM token refresh.
6. Send an FCM **notification** message with title/body and optional `data.link` using a targeted test device first. Then test `new_walls` topic delivery from your trusted backend. Do not expose a server credential or the device token in source control.
7. Test foreground: exactly one local alert should appear, including sound/badge where allowed. Tapping it should open the supplied link.
8. Test background and terminated states: verify Notification Center delivery and tapping to resume/launch the app and open the link.
9. Test denied permissions, Focus, offline/reconnect, token refresh, and the distribution/TestFlight build. Data-only messages have different delivery constraints and are not guaranteed to show a banner; this app only displays foreground messages that contain a notification payload.

Real APNs/FCM delivery has not been verified by the local unit tests. Apple/Firebase credentials and a live test message are required to complete this checklist.

Reference: [Firebase: Flutter FCM client setup](https://firebase.google.com/docs/cloud-messaging/flutter/client).

## Local regression checks

```sh
flutter test test/macos_platform_test.dart
flutter analyze lib/ui/views/macos lib/services/notification.dart \
  lib/services/revenuecat_service.dart lib/services/premium/ios_premium_service.dart
```

The macOS tests skip on other host operating systems. Existing mobile regression tests should also remain green.