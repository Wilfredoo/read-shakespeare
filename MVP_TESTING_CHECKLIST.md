# Read Shakespeare MVP Testing Checklist

## 1) Build and share with friends

- Build release APK:
  - `flutter build apk --release`
- APK output:
  - `build/app/outputs/flutter-apk/app-release.apk`
- Install on test device:
  - `adb install -r build/app/outputs/flutter-apk/app-release.apk`

## 2) Run with AI model config

- Example (OpenRouter):
  - `flutter run -d <device_id> --dart-define=OPENAI_API_KEY=<key> --dart-define=OPENAI_BASE_URL=https://openrouter.ai/api/v1 --dart-define=OPENAI_MODEL=meta-llama/llama-3.3-70b-instruct`

## 3) Functional checks

- Library:
  - Import EPUB
  - Close/reopen app, ensure book remains
  - Remove book from library
  - If file moved/deleted, app should prompt to remove it
- Reader pagination:
  - Swipe between pages
  - Use next/previous buttons
  - Page counter updates
- Resume:
  - Leave app mid-book and reopen
  - Reader resumes at same page
- AI explain:
  - Select sentence and tap Explain
  - Verify short explanation appears
  - Retry behavior on poor network
  - Same sentence should return faster (cache)

## 4) Stability checks

- Test at least 3 different EPUB files:
  - small text-only
  - medium with mixed formatting
  - larger/long book
- Rotate screen while reading
- Background/foreground app repeatedly

## 5) Privacy/legal minimum for friend testing

- Tell testers:
  - selected text + nearby context is sent to model provider
  - do not test with personal/sensitive data
- Keep API key as throwaway key with usage cap

## 6) Known MVP limitations

- Pagination is plain-text based (formatting/images may differ from rich EPUB layout)
- No account sync across devices
- API key currently client-side (not production-secure)
