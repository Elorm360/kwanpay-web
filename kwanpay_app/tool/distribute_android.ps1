# Builds a release APK and sends it to KwanPay's beta testers through
# Firebase App Distribution. Testers get an email with an install link.
#
#   .\tool\distribute_android.ps1 -Notes "What changed in this build"
#
# Needs: the Firebase CLI (npm i -g firebase-tools), signed in with
# `firebase login` as an owner of the "kwanpay" Firebase project, and
# android/key.properties for the release signing key.
#
# Before each new build, raise the build number in pubspec.yaml
# (version: 1.0.0+N), so testers' phones see it as an update.

param(
  [Parameter(Mandatory = $true)][string]$Notes,
  [string]$Groups = "beta-testers"
)

$ErrorActionPreference = "Stop"
$appId = "1:1027855646099:android:0b72d5864a86bd6e177c66"

Set-Location (Join-Path $PSScriptRoot "..")

flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw "The build failed." }

firebase appdistribution:distribute build/app/outputs/flutter-apk/app-release.apk `
  --app $appId `
  --project kwanpay `
  --groups $Groups `
  --release-notes $Notes
if ($LASTEXITCODE -ne 0) { throw "The upload failed." }
