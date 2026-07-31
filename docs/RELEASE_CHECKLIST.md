# Release Checklist — TerraJobs

Items that MUST be done before any store submission. Each was deliberately
configured for local development and is unsafe or non-compliant in production.

## iOS (before App Store submission)

- [ ] **Remove the ATS exception.** Delete the entire `NSAppTransportSecurity`
      dict (`NSAllowsArbitraryLoads = true`) from `mobile/ios/Runner/Info.plist`.
      It exists only so debug builds can reach the local Django server over
      plain `http://<Mac-LAN-IP>:8000`. Production talks HTTPS only.
- [ ] Replace free-Apple-ID personal-team signing with a paid Apple Developer
      Program team (required for TestFlight/App Store and for APNs push).

## Android (before Play Store submission)

- [ ] Replace the debug signing config in
      `mobile/android/app/build.gradle.kts` (`release` build type currently
      signs with the debug keystore) with a real upload keystore.

## Both platforms

- [ ] Build releases with an explicit production API base:
      `flutter build … --dart-define=API_BASE=https://api.terrajobs.uz`
      (release builds throw `StateError` at first network use if `API_BASE`
      is missing — see `mobile/lib/core/config.dart`).
