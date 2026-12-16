# PaceScript Teleprompter (Android + Windows, Flutter)

Private, ad-free teleprompter. No account, no analytics.

## Features
| Feature | Free | Pro |
|---|---|---|
| Script library, editor, paste from clipboard, import .txt/.md | yes | |
| Smooth auto-scroll, speed / font / colour / dim, mirror mode, dyslexia spacing | yes | |
| **Voice-follow scroll** (follows what you say) | yes | |
| Director cues: `[[smile]]` shows in colour, skipped by voice-follow | yes | |
| **Picture-in-Picture** (Android): floating prompter over video calls / live-stream apps | yes | |
| Line spacing, side margin, font family, text + background colour | yes | |
| Script templates (YouTube, Q&A, pitch, lesson, Reels, speech) + live word count / speaking time | yes | |
| Rate app, support email, privacy link | yes | |
| Countdown 0-10 s (also before recording) | yes | |
| Camera behind text, front/back switch, video recording 720p / 1080p | yes | |
| Bluetooth clicker / page-turner / foot-pedal support (they act as keyboards) | yes | |
| 4K recording | | yes |
| Phone / browser remote (second device on same Wi-Fi, PIN protected) | | yes |
| PDF + DOCX import (text PDFs; scanned PDFs need OCR) | | yes |
| Caption export (.srt) timed from your real reading pace | | yes |
| Windows overlay (always on top, adjustable opacity) + global hotkeys | | yes |

Keys (any keyboard/clicker): Space/Enter play-pause, PageUp/PageDown or Left/Right scroll,
Up/Down speed, +/- font, Home restart, Esc exit.
Windows global hotkeys (Pro): Ctrl+Alt + Space / Up / Down / Home / + / -.

## Build
```bash
bash tools/setup_platforms.sh   # creates android/ + windows/, applies name, permissions, SDK 36
flutter pub get
dart run flutter_launcher_icons # applies assets/icon.png (original artwork)
flutter run
```
Or push to GitHub and run the **build-pacescript** workflow (APK, AAB, Windows build, MSIX).

## Running the build (manual)
The workflow never runs by itself. On GitHub: **Actions** > **build-pacescript** > **Run workflow** > choose `both`, `android` or `windows` > **Run workflow**. (On a phone, if you don't see the button, open the page with "Desktop site" in the browser menu. The workflow file must be on your default branch.) When it finishes, open the run and download the files under **Artifacts**.

## Dependency versions
Versions were chosen without internet access. CI runs `flutter pub get` and, if the pins conflict, `flutter pub upgrade --major-versions`. Download the **resolved-pubspec** artifact from a green run and commit `pubspec.yaml` + `pubspec.lock` to freeze a working set.

## Renaming
`bash tools/rename_app.sh "New Name" newslug` updates the name everywhere (then delete `android/` + `windows/` and re-run setup if already generated). The slug becomes the Android package-id suffix and Windows exe name.

## Before publishing
0. Edit `lib/app_info.dart` (support email, privacy URL, Microsoft Store id).
1. Pro is **locked by default** (no edit needed). Never build a store release with `--dart-define=UNLOCK_ALL=true`; CI only does that when you tick "unlock_all" on a manual run, and such builds show a red TEST BUILD banner in About.
2. Play Console: create a **non-consumable in-app product** with id `pro_unlock`.
3. Change the Android applicationId from `com.pacescript.pacescript`; set up release signing.
4. `pubspec.yaml` `msix_config`: fill from Partner Center.
5. Add icon. Host the privacy policy + terms (templates in `docs/`).
6. **Read `docs/STORE_COMPLIANCE.md` first** (name conflict, Play target API 36, 16 KB alignment, privacy policy, Windows purchases).

## Known limits (honest list)
- **Windows has no purchase flow yet**, so `kWindowsAllFree = true` in `pro.dart` includes every feature on Windows (otherwise Pro could never be unlocked there). Do not advertise Pro on the Windows listing until you wire it. **Details:** Google Play Billing works on Android; for the
  Microsoft Store add the `windows_store` package (add-on purchase) inside `ProService`.
  Until then Windows Pro only unlocks via `kUnlockAllForTesting`, or you can make Windows fully free.
- Captions are exported as `.srt` (use in YouTube/CapCut/Premiere), not burned into the video.
- Voice-follow maps spoken words to scroll position proportionally; tune after real-world testing.
- Picture-in-Picture uses the `floating` package (Android 8+); the PiP window is view-only, so start scrolling or voice-follow first (the button auto-starts scrolling).
- Windows overlay does not hide itself from screen capture.
- Package versions were chosen without internet access in the authoring environment; if `flutter pub get` reports conflicts, bump the named package (pdfrx 2.x needs a recent Flutter).
- Not compiled/tested in the authoring environment: expect a few small fixes on first build
  (pdfrx, hotkey_manager and window_manager APIs change between versions).
