# Play Store release — Android companion app

How to get `mobile/` onto Android phones via a Google Play **internal test**.
The repo side (native shell, permissions, signing hook, Firebase wiring) is
done — see "What is already prepared". The steps under "One-time setup" need
your Google accounts and your keystore, so they are yours to do.

## What is already prepared

- Android shell checked in under `mobile/android/` (Flutter 3.47 template:
  AGP 9.1, Gradle 9.3.1 pinned in `gradle-wrapper.properties`, Kotlin 2.4).
  `gradlew` and the wrapper jar are gitignored; the Flutter tool injects them.
  Do not re-run `flutter create` over it.
- Application ID `com.familyboard.familyboardMobile` — same as the iOS bundle
  ID. minSdk 24 (Android 7.0), targetSdk / compileSdk 36 (Android 16), app
  label "FamilyBoard".
- `AndroidManifest.xml`:
  - `INTERNET` + `CHANGE_WIFI_MULTICAST_STATE` (mDNS rediscovery of the wall
    via `nsd`). `CAMERA` (QR pairing), `POST_NOTIFICATIONS` (FCM) and
    `ACCESS_NETWORK_STATE` are merged in from the plugins; the camera is
    declared optional, so Play does not filter out devices without one.
  - `familyboard://` intent filter: scanning the wall QR with the system
    camera opens the app, like the iOS URL type. Flutter deep linking is off
    (the router has no route for these links; pairing goes through the in-app
    scanner).
  - `<queries>` for `https` VIEW intents (calendar OAuth opens in the external
    browser via `url_launcher`).
- `res/xml/network_security_config.xml` allows cleartext HTTP. The wall is
  reached at `http://<LAN-IP>:3000` / `http://<host>.local:3000`, and domain
  rules cannot match IP ranges. HTTPS endpoints (relay, broker) still trust
  only system CAs.
- Icons and launch screen from `scripts/generate-app-icons.mjs` (adaptive
  icon + Android 13 themed/monochrome layer). Android 12+ system splash in
  `values-v31` / `values-night-v31`: CREAM / dark background with the
  bullseye vector `drawable/splash_icon.xml`.
- Release signing reads `mobile/android/key.properties` (gitignored). Without
  it, release builds are signed with the debug key — fine for
  `flutter run --release`, rejected by Play.
- Firebase is optional at build time: the Google Services Gradle plugin is
  applied only if `android/app/google-services.json` exists *and* contains
  `com.familyboard.familyboardMobile`; otherwise Gradle prints a warning and
  the app runs with push disabled (`main.dart` / `FcmService` tolerate a
  missing Firebase app).

## Mac toolchain (already installed on the dev Mac)

Flutter is not on `PATH` — prefix with
`export PATH="$HOME/development/flutter/bin:$PATH"`.

- JDK 17: `brew install openjdk@17`
- Android SDK at `~/Library/Android/sdk` (the Android Studio default path):
  command-line tools from developer.android.com, then
  `sdkmanager "platform-tools" "emulator" "platforms;android-36" "build-tools;36.0.0" "ndk;28.2.13676358" "system-images;android-36;google_apis;arm64-v8a"`
- `flutter config --android-sdk ~/Library/Android/sdk --jdk-dir /opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home`
- Emulator: AVD `fb_pixel_api36` (Pixel 8, Android 16, Google APIs —
  includes Play services, so FCM works). Start with
  `~/Library/Android/sdk/emulator/emulator -avd fb_pixel_api36`.

## One-time setup (needs your accounts)

### 1. Firebase Android app (push)

The existing Android app in Firebase project `familyboard-bff38` is
registered for the old ID `com.familyboard.familyboard_mobile` and no longer
matches.

1. Firebase Console → project `familyboard-bff38` → Project settings → *Your
   apps* → *Add app* → Android. Package name
   `com.familyboard.familyboardMobile`, nickname e.g. "FamilyBoard Android".
   The SHA-1 field can stay empty (FCM does not need it).
2. Download `google-services.json` and put it at
   `mobile/android/app/google-services.json` (gitignored — never commit it).
3. Optional: delete the old `com.familyboard.familyboard_mobile` app entry.

Android needs no APNs-style key; the wall's existing FCM service account
sends to Android tokens as-is.

### 2. Upload keystore (stays with you)

Play App Signing holds the real app-signing key; you only keep an *upload*
key. Create it yourself, outside the repo, and keep keystore + passwords in
your password manager:

```bash
mkdir -p ~/.familyboard
keytool -genkeypair -v -keystore ~/.familyboard/upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `mobile/android/key.properties` (gitignored):

```properties
storeFile=/Users/<you>/.familyboard/upload-keystore.jks
storePassword=<keystore password>
keyAlias=upload
keyPassword=<key password>
```

`storeFile` is resolved relative to `mobile/android/` if not absolute. A lost
upload key can be reset through Play Console support; a lost app-signing key
cannot — so let Play manage that one (the default).

### 3. Play Console app + internal test

1. Google Play developer account at <https://play.google.com/console>
   (one-time fee, identity verification).
2. *Create app*: name "FamilyBoard", default language, App, Free.
3. Fill the *Set up your app* tasks. Points specific to FamilyBoard:
   - **App access**: everything is behind pairing with a FamilyBoard wall →
     "All or some functionality is restricted", explain that the app is a
     companion to a self-hosted wall display and cannot be used without one.
   - **Ads**: none.
   - **Data safety**: the app sends data only to the family's own wall (and,
     with remote access on, through the familyboard.ch relay): calendar
     events, to-dos, chores, grocery items, notes, photos the user picks, a
     device name, and the FCM push token (Firebase). No ads, no analytics.
   - **Privacy policy URL**: the same as in App Store Connect.
4. *Testing → Internal testing → Create new release*. Accept Play App Signing
   when asked, upload `app-release.aab` (see below), save, roll out.
5. *Testers* tab: create an e-mail list, add yourself, copy the opt-in link,
   open it on the phone, then install FamilyBoard from the Play Store.

Internal testing has no review wait. Before a *production* release, personal
developer accounts must first run a closed test with a minimum number of
testers for a minimum period — check the current rule in the Play Console
dashboard.

When the store listing is public, point the broker's `APP_ANDROID_URL` at
`https://play.google.com/store/apps/details?id=com.familyboard.familyboardMobile`
(`familyboard.ch/app/android` currently shows "coming soon").

## Build & upload (repeat per release)

```bash
cd mobile
flutter build appbundle
```

Output: `mobile/build/app/outputs/bundle/release/app-release.aab`. Check the
Gradle output: if it warns about a missing `google-services.json`, push will
not work in that build.

Upload it as a new release under *Internal testing* (or promote an existing
one).

## Versioning

`mobile/pubspec.yaml` `version: 0.3.0+N` maps to `versionName 0.3.0` /
`versionCode N` (without `+N`, as today, `versionCode` is 1). Play rejects a
bundle whose `versionCode` is not higher than every one uploaded before —
bump `+N` before each upload, or pass it per build:
`flutter build appbundle --build-number=N`.

## Testing against a local wall in the emulator

```bash
# Repo root: throwaway demo wall (family "Muster", admin PIN 123456)
DATABASE_URL='file:../data/android-demo.db?connection_limit=1' node node_modules/prisma/build/index.js migrate deploy
DATABASE_URL='file:../data/android-demo.db?connection_limit=1' node scripts/dev-seed-demo.cjs
```

Start it with the `wall-android-demo` launch config (port 3200), get a code
via `POST /api/settings/pair-code {memberId, pin}`, then in the app choose
manual pairing with URL `http://10.0.2.2:3200` (the emulator's alias for the
Mac). Text can be typed from the Mac with `adb shell input text '<text>'`.

## Later: local-network permission

Android is phasing in a runtime permission for local-network access (LAN
addresses, mDNS), enforced only for apps that target a newer SDK. With
targetSdk 36 the app is not affected; check the Android behavior changes
whenever Flutter bumps `targetSdkVersion`, because the whole app depends on
reaching the wall in the LAN.
