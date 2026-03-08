# Production Setup (Android)

This project now supports release signing via `android/key.properties`.

## 1) Generate upload keystore (one time)

Run from `/Users/wilfredo/Desktop/projects/read_shakespeare/read_shakespeare_app/android`:

```bash
keytool -genkey -v \
  -keystore upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias upload
```

## 2) Create `android/key.properties`

Copy the template:

```bash
cp key.properties.example key.properties
```

Then update values:

- `storePassword`
- `keyPassword`
- `keyAlias`
- `storeFile` (default `../upload-keystore.jks` works if kept in `android/`)

## 3) Build release artifacts

From project root:

```bash
flutter build apk --release
flutter build appbundle --release
```

Outputs:

- APK: `build/app/outputs/flutter-apk/app-release.apk`
- AAB: `build/app/outputs/bundle/release/app-release.aab`

## 4) Verify signing (optional)

```bash
apksigner verify --verbose build/app/outputs/flutter-apk/app-release.apk
```

## Notes

- If `android/key.properties` is missing, build falls back to debug signing.
- For public Play Store release, always use the real upload key.
- Never commit `key.properties` or keystore files.
