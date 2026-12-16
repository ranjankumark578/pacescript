#!/usr/bin/env bash
# Generates android/ and windows/ folders and applies required config.
# Usage (from repo root):  bash tools/setup_platforms.sh
set -e

APP_NAME=$(sed -n "s/.*kAppName = '\([^']*\)'.*/\1/p" lib/app_info.dart)
SLUG=$(sed -n "s/^name: \(.*\)$/\1/p" pubspec.yaml | head -1)

if [ ! -d android ] || [ ! -d windows ]; then
  if [ -z "${APP_ORG:-}" ]; then
    echo "WARNING: APP_ORG not set; using com.yourname. Set APP_ORG=com.yourcompany before your first release (the Android package id cannot be changed later)."
  fi
  flutter create --no-pub --platforms=android,windows --org "${APP_ORG:-com.yourname}" --project-name "$SLUG" .
  rm -rf test   # default widget test references the template app
fi

M=android/app/src/main/AndroidManifest.xml
if ! grep -q RECORD_AUDIO "$M"; then
  sed -i 's|<application|<uses-permission android:name="android.permission.CAMERA"/>\n    <uses-permission android:name="android.permission.RECORD_AUDIO"/>\n    <uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.WAKE_LOCK"/>\n    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"/>\n    <application|' "$M"
fi
if ! grep -q RecognitionService "$M"; then
  sed -i 's|<queries>|<queries>\n        <intent><action android:name="android.speech.RecognitionService"/></intent>|' "$M"
fi

# Store-visible app name (launcher label, window title, file properties)
sed -i "s|android:label=\"[^\"]*\"|android:label=\"$APP_NAME\"|" "$M"
if [ -f windows/runner/main.cpp ]; then
  sed -i "s/window.Create(L\"[^\"]*\"/window.Create(L\"$APP_NAME\"/" windows/runner/main.cpp
fi
if [ -f windows/runner/Runner.rc ]; then
  sed -i "/FileDescription\|ProductName/ s/\"$SLUG\"/\"$APP_NAME\"/" windows/runner/Runner.rc
fi

# Picture-in-Picture
if ! grep -q supportsPictureInPicture "$M"; then
  sed -i '0,/<activity/s|<activity|<activity android:supportsPictureInPicture="true"|' "$M"
fi
# url_launcher (mailto + https) package visibility
if ! grep -q 'android.intent.action.SENDTO' "$M"; then
  sed -i 's|<queries>|<queries>\n        <intent><action android:name="android.intent.action.SENDTO"/><data android:scheme="mailto"/></intent>\n        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>|' "$M"
fi

# camera (CameraX) + speech_to_text need minSdk 24
for G in android/app/build.gradle android/app/build.gradle.kts; do
  [ -f "$G" ] || continue
  sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 24/; s/minSdkVersion flutter.minSdkVersion/minSdkVersion 24/; s/targetSdk = flutter.targetSdkVersion/targetSdk = 36/; s/targetSdkVersion flutter.targetSdkVersion/targetSdkVersion 36/; s/compileSdk = flutter.compileSdkVersion/compileSdk = 36/; s/compileSdkVersion flutter.compileSdkVersion/compileSdkVersion 36/' "$G"
done

# Some plugins compile Java and Kotlin for different JVM targets; warn instead of failing.
GP=android/gradle.properties
if [ -f "$GP" ] && ! grep -q kotlin.jvm.target.validation.mode "$GP"; then
  printf '\nkotlin.jvm.target.validation.mode=warning\n' >> "$GP"
fi

# Older plugins (e.g. file_picker) pin an old compileSdk; force 36 on every plugin module.
cat > android/sdk-fix.gradle <<'GRADLE'
subprojects {
    afterEvaluate { p ->
        def ext = p.extensions.findByName('android')
        if (ext != null && p.name != 'app') ext.compileSdk = 36
        // AGP's release lint crashes on some plugins; it does not affect the built app.
        if (ext != null) ext.lint.checkReleaseBuilds = false
        p.tasks.matching { it.name.startsWith('lintVital') }.configureEach { enabled = false }
    }
}
GRADLE
# Must sit at the top, before Flutter's evaluationDependsOn(":app").
if [ -f android/build.gradle.kts ]; then
  grep -q sdk-fix android/build.gradle.kts || sed -i '1i apply(from = "sdk-fix.gradle")' android/build.gradle.kts
elif [ -f android/build.gradle ]; then
  grep -q sdk-fix android/build.gradle || sed -i "1i apply from: 'sdk-fix.gradle'" android/build.gradle
fi

echo "Platform setup done."
