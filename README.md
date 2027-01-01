<p align="center">
  <a href="https://github.com/SurfacePHP/surface"><img src="docs/banner.svg" alt="SurfacePHP Firebase" width="100%"></a>
</p>

<p align="center"><strong>Firebase Cloud Messaging for SurfacePHP on Android and iOS</strong></p>

<p align="center"><a href="LICENSE">MIT</a> · <a href="https://opencollective.com/surfacephp">Sponsor SurfacePHP</a></p>

Android FCM for custom SurfacePHP mobile builds. This package is independent
of the NSH `Push` API. No Surface Go support in this version.

## Setup

Register the Android application ID in Firebase. Keep `google-services.json`
outside the application directory. Use the Firebase **client** configuration,
never a service account key. Restrict the client API key in Google Cloud.

```sh
# Run inside your project with the private catalog configured.
surface plugin add firebase
export SURFACE_ANDROID_APP_ID=dev.example.app
php vendor/bin/firebase-config /outside/project/google-services.json "$SURFACE_ANDROID_APP_ID"
surface check . --platform android
surface build . ../app.apk --platform android
```

Requires PHP 8.4 with ZIP on the build
host, SurfacePHP 0.5.0+, Gradle 8.14.5 and JDK 17 or 21. With `surface plugin add`
the generated AAR lives under `.surface/android/<application-id>/firebase/`.
Keep this directory private. `surface plugin sync` preserves it. Set
`SURFACE_ANDROID_APP_ID` for both `check` and `build`. An ordinary Composer
installation still generates the AAR inside the installed package.
Run the command after a clean install and whenever the app ID or Firebase
project changes. Never share a generated vendor directory between builds.

## Registration

```php
use Surface\Firebase\Firebase;

Firebase::requestPermission()->then(function (bool $allowed) use ($saveToken, $failed) {
    if ($allowed) {
        Firebase::register()->then($saveToken, $failed);
    }
}, $failed);
```

Use closures for `$saveToken` and `$failed`. Ask after explaining notifications
to the user. OS permission and FCM registration are separate. Auto-init starts
disabled; successful registration enables refresh. Send the token to your
authenticated backend over HTTPS. Never log it. On logout, remove the backend
association and call `Firebase::unregister()` to disable refresh, clear events
and delete the token. Retry failed cleanup.

Rebuild the Android client on upgrade. Granting notification permission is
independent of registration. A denial returns `false`; an unresponsive prompt
reports `permission_timeout` after two minutes. FCM token changes have a
60-second deadline (`registration_timeout` or `unregistration_timeout`).
Wait for completion before starting another change (`busy`). Host destruction
cancels pending callbacks. Late token results cannot re-enable a logged-out
account. On `registration_failed`, `unregistration_failed` or
`firebase_unavailable`, check the app-specific configuration, Play Services
and connectivity. A failed deletion can require a retry on a later launch.

## Events

Call `Firebase::nextEvent()->then($handle, $failed)` on resume and periodically
while active. Consume until the callback receives `null`.

* `message`: `sentAt` in milliseconds, `data`, optional `id`, `title` and `body`.
* `tokenChanged`: call `register()` again and update your backend.
* `messagesDeleted`: refresh state from your server.

The service queues the latest 32 events in app-private preferences. Avoid
sensitive payloads. Android handles background notification messages through
the system tray; notification taps are not forwarded. Use data-only messages
for queue delivery, subject to Android background restrictions. Foreground
events do not automatically display a banner.

Run `bash tests/config.sh` and `php tests/contract.php /path/to/surface/autoload.php`.
For a live test, use a device with Google Play services, register, send a test
notification from Firebase Console and compare foreground and background behavior.


## Additional platforms

iOS: use the platform-bridges SDK. Build `ios/Bridge.swift` in a Swift 5 iOS dynamic framework target named `SurfaceFirebase`. Link FirebaseCore and FirebaseMessaging (Firebase iOS SDK 11). Include the matching GoogleService-Info.plist in the main app. Sign with Push Notifications and aps-environment. Only APNs delegate deliveries are queued; notification taps are not included. sentAt falls back to receipt time. Call register after permission and on subsequent launches. Embed and sign the framework and dependencies under Frameworks before signing the app. Device testing required.

On both Apple platforms rebuild the Swift framework and the host together.
Registration and unregistration share a single slot with a 60-second deadline.
The permission prompt has a separate 120-second deadline. The updated Swift
bridge invalidates pending token callbacks on timeout or `host_closed` and
clears local delivery before attempting deletion. A failed unregistration
may still require server-side cleanup. Treat `invalid_event` as a malformed
queue item; call `nextEvent()` again for the next item.


## macOS desktop

Build `bash native/macos/build.sh /absolute/path/libsurface_plugin_firebase.dylib` for macOS 13+. Build the shared ios/Bridge.swift as a macOS SurfaceFirebase framework with FirebaseCore and FirebaseMessaging. Embed the framework and GoogleService-Info.plist in the signed app, with the com.apple.developer.aps-environment entitlement. Requires the NSH standalone app delegate and SDK feat/platform-bridges. Register on each launch after consent; only running-app delegate deliveries after registration are queued. Existing APNs delegate implementations are not replaced.
