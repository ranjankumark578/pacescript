# Store & legal readiness checklist

I am not a lawyer, and this is not legal advice. It lists what Google Play and Microsoft
Store require (checked against their published policies in December 2026) and what to do about each.
Policies change: re-read the linked policy pages on the day you submit.

## A. Blockers: fix before you submit
| # | Item | Why | Action |
|---|------|-----|--------|
| 1 | **App name** | Working name is now **PaceScript** (changed from "PromptFlow", which collides with Microsoft's Azure "Prompt flow"). Public web searches (Dec 2026) found no exact-match teleprompter app, but web search is NOT a trademark clearance, and it mostly covered the Apple App Store. | Before submitting: search USPTO TESS/Trademark Search, EUIPO TMview, WIPO Global Brand Database, Google Play, Microsoft Store, Google. If clear, reserve the name in Partner Center and consider filing a trademark. To change: `bash tools/rename_app.sh "New Name" newslug`. |
| 2 | **Developer identity & privacy policy** | Play: privacy policy link required in Play Console AND in the app; must name the developer entity; public, non-PDF URL. Microsoft 10.5.1: required if the app accesses/transmits personal info (camera/mic capabilities trigger this). | Fill and host `docs/PRIVACY_POLICY.md`; set `kDeveloperName`, `kPrivacyUrl`, `kTermsUrl`. |
| 3 | **Pro unlock switch** | Fixed: Pro is locked by default; unlocking needs `--dart-define=UNLOCK_ALL=true`. CI guards the default and marks unlocked builds with a red banner. | Test Pro with `flutter run --dart-define=UNLOCK_ALL=true`; for release build normally. Test the real purchase on a Play testing track with a licence-tester account. |
| 4 | **Windows has no purchase flow** | Microsoft 10.8: digital goods in non-game apps must use the Store in-app purchase API or a secure third-party purchase API. | `kWindowsAllFree = true` makes Windows fully free for now (no Pro mention in the Windows listing). To sell Pro on Windows, integrate a Store add-on purchase in `ProService`, then set the flag to false. |
| 5 | **Android package id** | Cannot change after first upload. | Build with `APP_ORG=com.yourcompany` (CI: repository variable `APP_ORG`). |

### Name research log (December 2026)
| Candidate | Result | Decision |
|---|---|---|
| PromptFlow | Microsoft "Prompt flow" (Azure AI / open-source `promptflow`) | Rejected: confusion with a Microsoft product, worst on Microsoft Store |
| Cue* names (CueScroll, CueSync, CueCam, CuePrompt, CueUp, CueVoice, Cueleaf, OnCue, iCue) | Many existing teleprompter apps use "Cue" | Rejected: saturated |
| Autocue, Teleprompter, Teleprompter.com, PromptSmart, Rollscript, ScriptSlide | Existing teleprompter brands/products | Avoid (ScriptGlide rejected: one letter from ScriptSlide) |
| SpeakLine, Wordrail | SpeakLine is an existing app; "Word Rails" is a registered US trademark (software) | Rejected |
| **PaceScript** | No exact match found in searches | Working name; needs official clearance |

## B. Google Play
- **Target API:** new apps and updates must target Android 16 (API 36) from Aug 31, 2026. `tools/setup_platforms.sh` sets compile/target SDK 36. Verify the built AAB.
- **16 KB page size:** apps targeting Android 15+ must support 16 KB pages; updates are blocked from Feb 1, 2027 otherwise. The app has native code (Flutter engine, PDFium via pdfrx, plugins). CI runs `zipalign -P 16`; also check Play Console > App bundle explorer. If a plugin is unaligned, upgrade it.
- **Data safety form:** mandatory even if you collect nothing. Suggested answers (you are responsible for accuracy): no data collected by you; no data shared; no ads; no tracking; encryption in transit N/A. Voice-follow audio goes to the OS speech service, not to you; read Google's "ephemeral processing"/service-provider guidance and decide whether to declare it. Be conservative; mismatches with the policy are the usual rejection reason.
- **Permissions:** CAMERA, RECORD_AUDIO (runtime prompts handled by plugins), INTERNET, WAKE_LOCK, WRITE_EXTERNAL_STORAGE (max SDK 28). No SMS/contacts/location/broad media permissions. In Play Console give a short justification: camera = video preview/recording; microphone = recording and voice-follow.
- **In-app disclosure:** voice notice (`kVoiceNotice`) is shown once before voice-follow; privacy link is in the menu and About screen.
- **Billing:** digital unlocks on Android must use Google Play Billing (implemented via `in_app_purchase`). Create non-consumable `pro_unlock`; show the price clearly; test with licence testers.
- **Content rating (IARC) & target audience:** answer honestly; choose 13+ (or 18+) target audience to avoid Families Policy obligations unless you intend a children's app.
- **Account requirements:** verify your developer identity; new personal accounts may have closed-testing requirements before production: check Play Console.
- **Icon/branding:** the repo includes an original icon (`assets/icon.png`); `dart run flutter_launcher_icons` applies it so the app does not ship with the default Flutter logo. Replace it with your own final artwork if you prefer.
- **No ads, no ad ID:** do not add an SDK later without updating policy, Data safety and permissions.

## C. Microsoft Store
- **Privacy policy URL** in Partner Center (and keep it linked in-app). Partner Center marks it required if capabilities allow personal info.
- **Capabilities:** webcam, microphone, internetClient, internetClientServer, privateNetworkClientServer (remote server). Flutter/MSIX packaging also declares `runFullTrust` (restricted); explain in the certification notes: "desktop app packaged with MSIX".
- **Age rating questionnaire**; **10.1 accurate representation**: describe features as they really work (see D).
- **10.8 purchases:** see A4.
- **Name reservation:** reserve in Partner Center; the name must not infringe others' trademarks (11.2).

## D. Marketing claims: keep them true
- Do NOT say "nothing leaves your device" or "100% offline": voice-follow uses the OS speech service (may be cloud-based). Say "no ads, no account, no analytics; your scripts and videos stay on your device".
- Do not claim medical/therapeutic benefits ("cures/treats dyslexia"). The setting is called "wide letter & word spacing (reading aid)".
- Do not use the competitor's name, icon, screenshots, or listing text. Write your own listing, use your own icon/screenshots, and use generic words ("teleprompter", "script reader") only descriptively.
- Template scripts in the app are original text written for this project.

## E. Open-source & third-party
- Packages are open-source (mostly BSD-3 / MIT / Apache-2.0; pdfrx is MIT, bundling PDFium under BSD-style licence): confirm each on pub.dev (`dart pub deps`). The attribution text is shown by **About > Open-source licenses** (Flutter collects licence files of all packages automatically); keep that screen in the app.
- Do not add GPL/AGPL packages without a legal review.
- Pro/feature code you write is yours; AI-assisted code should be reviewed like any contractor code.

## F. Other legal housekeeping
- Business: register as sole trader/company as required locally; taxes for store revenue; Play/Partner Center tax forms.
- Terms of Use (`docs/TERMS_OF_USE.md`): recording-consent reminder, content responsibility.
- GDPR/UK/CCPA: you collect no data now, so duties are light, but the privacy policy must stay accurate. Re-assess before adding analytics, crash reporting, accounts or cloud sync.
- Accessibility/consumer laws (e.g. EU EAA, from June 2025) can apply to commercial apps sold in the EU: check applicability for your situation.

## G. Pre-submit commands
```bash
flutter pub get && dart pub deps --style=compact   # review licences/versions
flutter analyze
flutter build appbundle --release                   # upload this to Play
$ANDROID_HOME/build-tools/36.0.0/zipalign -c -P 16 -v 4 build/app/outputs/flutter-apk/app-release.apk
flutter build windows --release && dart run msix:create --store
```

## H. Refunds: what you can and cannot control (checked December 2026)
**You cannot make purchases non-refundable on the stores, and a blanket "no refunds ever" statement can be unlawful.** What you can do is set a clear policy and avoid giving refunds yourself.

| Question | Google Play | Microsoft Store |
|---|---|---|
| Can the store refund without you? | **Yes.** Users can request a refund through Google Play within 48 hours of purchase. Google also refunds as a courtesy or where the law requires, under the Developer Distribution Agreement. Refunds are deducted from your payout. | **Yes.** Microsoft says digital goods are generally not refundable unless the offer or law allows it, but it processes eligible requests itself (commonly within 14 days and with little use). Rules vary by region. |
| After that window? | The user is told to contact **you**. You may refund "according to your policies and applicable laws"; you may decline within your stated policy and the law. | Microsoft decides; you do not receive the request first. |
| Your obligation | You must issue refunds in line with your policy, tell users about changes, and make sure the policy complies with local law (Play Console help). | Follow Microsoft Store policies and consumer law. |
| Law | EU/UK/other consumer rights (faulty digital content, withdrawal rights unless validly waived, Australian Consumer Law, etc.) cannot be contracted away. | Same. |

**What this repo now does**
- `kRefundNotice` (lib/app_info.dart) shows an accurate "final sale unless the store or the law gives a right" message on the purchase dialog and the About screen.
- `docs/TERMS_OF_USE.md` clause 5 states the same policy.
- Pro is a **one-time purchase, not a subscription**. If you later add subscriptions, Play's Subscriptions policy requires clear price/renewal disclosure and easy cancellation; "no refund for the current period" can be stated, but statutory rights still apply.
- Optional `kRevokeAfterMissedChecks` (pro.dart, default 0 = off) removes Pro after the store stops reporting the purchase (refund/chargeback). Test on a Play testing track before turning it on; a bug would lock out paying users. A server using Google's Voided Purchases API is the robust way.

**What you should do**
1. Put one sentence in your store listing/description: "One-time purchase. Refunds follow Google Play / Microsoft Store policy and applicable law."
2. Reply to refund emails with the same policy; do not promise or imply that refunds are impossible.
3. Keep your support email monitored (Play sends users to you after 48 hours).
4. Have a lawyer check the wording for the countries you sell in (especially the EU/UK).
