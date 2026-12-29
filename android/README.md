# Android client notes

No Android project exists in the workspace yet, so this folder holds a reference
implementation (`RadioPlayer.kt`) rather than a buildable app.

## 1. Dependency

In the app module's `build.gradle.kts`:

```kotlin
dependencies {
    implementation("androidx.media3:media3-exoplayer:1.11.2") // current stable, Dec 2026
}
```

## 2. Permission

In `AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.INTERNET" />
```

The Serveo URL is `https://`, so no cleartext/network-security-config is needed.

## 3. Usage

```kotlin
class MainActivity : ComponentActivity() {
    private lateinit var radio: RadioPlayer

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        radio = RadioPlayer(this)
        // wire an editable URL field (default: the current tunnel stream URL)
        // and call radio.play(url) when the user taps Play
    }

    override fun onDestroy() {
        radio.release()
        super.onDestroy()
    }
}
```

The stream URL has the form:

```
https://ranjith-radio-poc.serveousercontent.com/listen/demo_broadcast_room/radio.aac
```

- The hostname is stable across tunnel reconnects and `start-poc.sh` restarts
  (override the subdomain with `SERVE_SUBDOMAIN=... ./start-poc.sh`).
- `RadioPlayer.kt` sends `serveo-skip-browser-warning: true`, which bypasses
  Serveo's free-tier browser warning page for the player, and it retries forever
  after playback errors. Only the browser (Web DJ on the Mac) shows the warning
  page, once; click **Continue to Site** there.

Out of scope for the POC: background playback (`MediaSessionService`), notifications,
and persistent URL storage.
