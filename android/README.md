# ZeroScroll for Android

The Android app uses Kotlin, Jetpack Compose, Material 3, and Android WebView.
Build with JDK 17 and Gradle 8.11.1:

```text
gradle :app:assembleDebug
```

The Gradle build copies `youtube.js` and `instagram.js` from
`../ZeroScroll/Filters/` into generated app assets, keeping the iOS filter files
as the single source of truth.
