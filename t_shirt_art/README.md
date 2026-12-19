# T-Shirt Art

Standalone Flutter application for the T-Shirt Art printing marketplace.

## Product direction
- Arabic-first, with English available in settings.
- Dedicated printing marketplace only; no FigHub regular products or group offers.
- Reuses the existing 3D Printing marketplace, business catalog, print orders, and printing chat services.
- One unified conversations area for printing customers and businesses.
- Independent Android application ID: `com.tshirtart.app`.
- Brand palette sampled from the supplied logo: royal blue, burgundy, warm gold.

## Backend note
The initial app reuses the existing FigHub Firebase project and the established `print_*` Firestore collections and Cloudinary Worker integration. Keep the existing FigHub app and its production rules untouched. The current Firebase options are copied from FigHub only to keep the debug scaffold buildable. Before device login, notifications, or production use, register Android app `com.tshirtart.app` in Firebase, download its `google-services.json`, add the Google Services Gradle plugin, and regenerate `lib/firebase_options.dart` with FlutterFire CLI. Until that is complete, do not treat Firebase connectivity as validated. The printing catalog and admin roles currently reuse FigHub's existing `print_*` collections and `users` role records; confirm this shared-backend behavior is intentional before launch. Review Firestore rules and chat query scoping for the dedicated T-Shirt Art client before rollout.

## Firebase setup
See [FIREBASE_SETUP.md](FIREBASE_SETUP.md) before testing authentication, push notifications, or distributing the app.

## Build
From this directory:
```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```
