# Firebase setup for T-Shirt Art

T-Shirt Art has its own Android application identity, but the first version intentionally shares the FigHub Firebase project so the existing printing catalog, business profiles, user roles, and printing orders remain visible to the same accounts.

## Register the new Android app

In Firebase Console, open project `fighub-egypt-2026` and add an Android app with this exact package name:

```
com.tshirtart.app
```

Download the new app's `google-services.json` into `t_shirt_art/android/app/`. Do not copy the FigHub app's file.

## Regenerate FlutterFire options

From the `t_shirt_art/` directory, run:

```sh
dart pub global activate flutterfire_cli
flutterfire configure --project=fighub-egypt-2026 --platforms=android
```

Select the Android app whose package is `com.tshirtart.app`. Confirm that `lib/firebase_options.dart` now contains the new Android app ID while the Firebase project ID remains `fighub-egypt-2026`.

## Before production

- Verify Firebase Authentication providers and anonymous sign-in are enabled.
- Verify Firestore rules permit the intended printing collections and restrict admin-only catalog writes.
- Verify push notifications separately; the current Worker and OneSignal integration are shared with FigHub and need an explicit T-Shirt Art routing/configuration decision.
- Confirm that T-Shirt Art and FigHub should share users and printing data. If a fully isolated customer database is desired, create a separate Firebase project and migrate the printing catalog deliberately instead of changing the project ID casually.
- Do not deploy modified production Firestore rules as part of this app build.

The checked-in Firebase options are currently copied from FigHub only as a temporary development scaffold. They are not proof that the new Android app has been registered.
