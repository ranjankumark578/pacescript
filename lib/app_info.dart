// ============ EDIT BEFORE PUBLISHING ============
// 1) Name. "PaceScript" is a WORKING name: I found no exact-match teleprompter app or
//    obvious conflict in public web searches, but that is NOT a trademark clearance.
//    Run official searches (see docs/STORE_COMPLIANCE.md section A1) before you submit.
//    Change it everywhere with:  bash tools/rename_app.sh "New Name" newslug
//    (kAppSlug becomes your Android package id suffix and Windows exe name: permanent after release).
const String kAppName = 'PaceScript';
const String kAppSlug = 'pacescript';
const String kAppVersion = '1.0.0';
// 2) The legal name shown in the store listing; it must also appear in the privacy policy.
const String kDeveloperName = 'YOUR LEGAL NAME OR COMPANY';
const String kSupportEmail = 'support@yourdomain.com';
// 3) Public, non-PDF URLs (host docs/PRIVACY_POLICY.md and docs/TERMS_OF_USE.md as web pages).
const String kPrivacyUrl = 'https://yourdomain.com/privacy';
const String kTermsUrl = 'https://yourdomain.com/terms';
const String kMicrosoftStoreId = ''; // Store ID from Partner Center (for "Rate" on Windows)

const String kVoiceNotice =
    'Voice-follow uses your device\'s built-in speech recognition. On Android this service '
    'is provided by Google and, depending on your device and settings, may send audio to '
    'Google servers to turn it into text. This app does not record, store or receive your voice.';

const String kRefundNotice =
    'One-time purchase, not a subscription. Purchases are final and we do not offer refunds '
    'ourselves, except where the store\'s policy or the law gives you a right to one. '
    'Refund requests are decided by Google Play / Microsoft Store (for example, Google Play '
    'allows requests within 48 hours of purchase). Your statutory consumer rights are not affected.';
