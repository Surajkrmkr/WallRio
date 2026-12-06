# Wallrio

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## iPhone Duo Validation

Status as of 2026-11-30: implementation and partial validation, not full device certification.

- iOS supports portrait and both landscape orientations.
- Wallpaper grids and content/sheet width limits follow the current window width.
- The onboarding intro and dropoff offer content scroll in short windows.
- The actual intro widget is tested at 382x678, 466x678, 669x951, 951x669, and 678x382 points, including its Continue action.
- The simulator build launched on iPhone Duo. Explore, Live, Collections, Categories, Desktop, and the live detail screen were exercised without reported Flutter runtime errors after the layout fixes.
- The Photos save request remained at 0% without a Photos authorization prompt or record. Its native request did not complete; the cause is unresolved. Successful Photos saving and permission denial/recovery are not verified.
- Switching screen power with `simctl` caused a system-shell failure and is not a valid fold/unfold test. Native fold/unfold transitions, state preservation, and unfolded workflows still require validation.
- Real purchases, restore with an entitled account, authentication, search, favorites, and share-sheet completion still require end-to-end checks.

Run the focused regressions with:

```sh
flutter test test/responsive_test.dart test/widget_test.dart test/macos_platform_test.dart test/android_subscription_access_test.dart
```

iOS saves wallpapers to Photos for manual setup. Android-only auto-change and direct one-tap wallpaper application must not be advertised as iOS features. The current iOS live-save path exports a video, not a Live Photo.

Piyush