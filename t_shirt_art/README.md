# T-Shirt Art

Standalone Flutter application for the T-Shirt Art printing marketplace.

## Product direction
- Arabic-first, with English available in settings.
- Dedicated printing marketplace only; no FigHub regular products or group offers.
- Printing-only UI and workflows, implemented in a separate app codebase.
- Independent Android application ID: `com.tshirtart.app`.
- Brand palette sampled from the supplied logo: royal blue, burgundy, warm gold.

## Strict backend isolation
T-Shirt Art must have its own Firebase project, Authentication users, Firestore database/rules/indexes, Cloudinary cloud and credentials, Cloudflare Worker, and OneSignal app/configuration. No FigHub project IDs, API keys, Worker endpoints, Cloudinary credentials, user records, chat data, orders, or notifications may be reused.

Firebase options are intentionally unconfigured in this branch. Backend startup must not be considered ready until a new Firebase project is created and FlutterFire CLI generates T-Shirt Art-only options. The Firebase setup guide describes the independent setup sequence.

## Build
From this directory:
```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

A debug APK built before backend setup is UI/build verification only; authentication, catalog, uploads, chat, and push are not ready for device acceptance.
