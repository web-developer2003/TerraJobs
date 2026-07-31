# Testing TerraJobs on a Physical iPhone (free Apple ID)

You do NOT need a paid Apple Developer account to install debug builds on
your own iPhone. A free Apple ID gives "personal team" signing with two
limitations: the install expires after **7 days** (just run again to
re-sign), and push notifications (APNs) are unavailable (in-app realtime
over websockets still works).

Prerequisites: Xcode installed and opened once (accept the license), iPhone
and Mac on the **same Wi-Fi**, backend running on `0.0.0.0:8000`
(see GETTING_STARTED.md section 1).

## 1. One-time: add your Apple ID to Xcode

1. Open Xcode → **Settings…** (⌘,) → **Accounts** tab.
2. Click **+** (bottom-left) → **Apple Account** → sign in with your Apple ID.
3. Your account appears with a team named **"<Your Name> (Personal Team)"**.

## 2. One-time: select the team for the Runner target

1. Open the iOS workspace:

   ```bash
   open mobile/ios/Runner.xcworkspace
   ```

2. In the left sidebar select the **Runner** project → **Runner** TARGET →
   **Signing & Capabilities** tab.
3. Check **"Automatically manage signing"**.
4. **Team:** pick your **Personal Team**.
5. Bundle Identifier should read `uz.terrajobs.app`. If Xcode reports the
   identifier is unavailable (someone else's free team claimed it), append a
   suffix like `uz.terrajobs.app.<yourname>` — dev-only, harmless.
6. Xcode creates the provisioning profile automatically. A yellow "profile
   will expire in 7 days" note is expected with a free account.

## 3. One-time: enable Developer Mode on the iPhone (iOS 16+)

1. Plug the iPhone into the Mac with a cable; tap **Trust** on the phone
   when asked, and enter the passcode.
2. On the iPhone: **Settings → Privacy & Security → Developer Mode** → ON.
   (The toggle only appears after the phone has been connected to Xcode
   once — do step 1 first, or run `flutter run` once and let it fail.)
3. The iPhone restarts; confirm **Turn On** after the restart.

## 4. Run the app on the phone

```bash
cd mobile
flutter devices                      # find the iPhone's device id
ipconfig getifaddr en0               # your Mac's LAN IP (try en1 if empty)
flutter run -d <device-id> --dart-define=API_BASE=http://<LAN-IP>:8000
```

First launch only: the app icon appears but iOS blocks it as an untrusted
developer. On the iPhone go to **Settings → General → VPN & Device
Management** → tap your Apple ID under *Developer App* → **Trust**. Launch
again.

When the app first talks to the backend, iOS shows a **"TerraJobs would like
to find and connect to devices on your local network"** prompt — tap
**Allow** (this is the `NSLocalNetworkUsageDescription` permission; denying
it blocks the LAN API connection).

## 5. The 7-day re-sign cadence

Free-provisioning profiles expire after 7 days; the app then refuses to
launch ("app is no longer available"). Nothing is lost — reconnect the
phone and `flutter run` (or press ▶ in Xcode) to re-sign and reinstall.
A paid Apple Developer membership ($99/yr) removes the limit and unlocks
APNs push — tracked in docs/RELEASE_CHECKLIST.md.

## 6. Optional: wireless debugging

With the phone connected by cable once: in Xcode open **Window → Devices
and Simulators**, select the iPhone, check **"Connect via network"**.
Afterwards `flutter run -d <device-id>` works over Wi-Fi (slower installs;
keep a cable handy for the first setup and big transfers).

## Troubleshooting

| Symptom | Fix |
|---|---|
| "Untrusted Developer" alert on launch | Settings → General → VPN & Device Management → your Apple ID → **Trust** |
| `flutter run` fails: "requires a development team" | Xcode → Runner target → Signing & Capabilities → select your Personal Team (section 2) |
| "Developer Mode disabled" when launching | Settings → Privacy & Security → Developer Mode → ON, restart (section 3) |
| App launches but every request fails / spinner forever | Backend not on `0.0.0.0:8000`, wrong `API_BASE` LAN IP, or phone on a different Wi-Fi. Test from the phone's Safari: `http://<LAN-IP>:8000/api/` should answer. |
| Requests blocked, Xcode console mentions App Transport Security | The dev ATS exception (`NSAllowsArbitraryLoads`) is missing from `mobile/ios/Runner/Info.plist` — it ships in this repo; if you regenerated the iOS folder, restore it (and never run `flutter create .`). |
| Local-network permission never prompted / was denied | Settings → Privacy & Security → Local Network → enable **TerraJobs** |
| Worked last week, now "app is no longer available" | 7-day free-provisioning expiry — reconnect and `flutter run` to re-sign (section 5) |
| Xcode wants a multi-GB download on first build | One-time iOS platform download — let it finish |
