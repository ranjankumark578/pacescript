#!/usr/bin/env bash
# Rename the app everywhere (display name + slug).
# Usage: bash tools/rename_app.sh "New Name" newslug
# slug: lowercase letters/digits/underscore; becomes the Dart package, Android package-id suffix, Windows exe name.
set -e
NEW_NAME="$1"; NEW_SLUG="$2"
if [ -z "$NEW_NAME" ] || [ -z "$NEW_SLUG" ]; then echo 'usage: bash tools/rename_app.sh "New Name" newslug'; exit 1; fi
case "$NEW_SLUG" in *[!a-z0-9_]*|[0-9]*|"") echo "slug must be lowercase letters/digits/_ and not start with a digit"; exit 1;; esac
OLD_NAME=$(sed -n "s/.*kAppName = '\([^']*\)'.*/\1/p" lib/app_info.dart)
OLD_SLUG=$(sed -n "s/^name: \(.*\)$/\1/p" pubspec.yaml | head -1)
FILES=$(grep -rlE "$OLD_NAME|$OLD_SLUG" --exclude-dir=.git --exclude-dir=build --exclude-dir=.dart_tool --exclude-dir=android --exclude-dir=windows --exclude=rename_app.sh . || true)
for f in $FILES; do sed -i "s/$OLD_NAME/$NEW_NAME/g; s/$OLD_SLUG/$NEW_SLUG/g" "$f"; done
echo "Renamed '$OLD_NAME'/$OLD_SLUG -> '$NEW_NAME'/$NEW_SLUG in:"; echo "$FILES"
echo "If android/ or windows/ already exist, delete them and re-run tools/setup_platforms.sh."
