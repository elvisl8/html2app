#!/usr/bin/env bash
# Builds the Swift WKWebView template and copies the unsigned IPA to assets/template.ipa.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root/template-ios"
xcodebuild -project TemplateApp.xcodeproj -scheme TemplateApp -configuration Release -sdk iphoneos -derivedDataPath "$root/template-ios/build" CODE_SIGNING_ALLOWED=NO
# xcodebuild converts Info.plist to binary format, but the web patcher only
# handles XML plists: convert it back before zipping the template.
plutil -convert xml1 "$root/template-ios/build/Build/Products/Release-iphoneos/TemplateApp.app/Info.plist"
mkdir -p "$root/assets"
rm -rf "$root/template-ios/Payload" "$root/template-ios/template.ipa"
mkdir -p "$root/template-ios/Payload"
cp -R "$root/template-ios/build/Build/Products/Release-iphoneos/TemplateApp.app" "$root/template-ios/Payload/"
cd "$root/template-ios"
zip -qry template.ipa Payload
cp template.ipa "$root/assets/template.ipa"
