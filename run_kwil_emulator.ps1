$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$sdk = Join-Path $root '.android-sdk'
$env:ANDROID_HOME = $sdk
$env:ANDROID_SDK_ROOT = $sdk
$env:ANDROID_AVD_HOME = Join-Path $root '.android-avd'
$emulator = Join-Path $sdk 'emulator\emulator.exe'
$adb = Join-Path $sdk 'platform-tools\adb.exe'
$apk = Join-Path $root 'build\app\outputs\flutter-apk\app-release.apk'
$serial = 'emulator-5554'

if (-not (Test-Path $apk)) { throw "Release APK not found: $apk" }
$state = & $adb -s $serial get-state 2>$null
if ($state -eq 'device') {
    $device = (& $adb -s $serial shell getprop ro.product.device).Trim()
    if ($device -ne 'emu64xa') { throw "Port 5554 is connected to another device ($device). Close it and try again." }
} else {
    Start-Process -FilePath $emulator -ArgumentList @('-avd', 'KwilTest', '-port', '5554', '-gpu', 'swiftshader_indirect') | Out-Null
    & $adb -s $serial wait-for-device
}

$deadline = (Get-Date).AddMinutes(3)
do {
    $booted = (& $adb -s $serial shell getprop sys.boot_completed).Trim()
    if ($booted -eq '1') { break }
    if ((Get-Date) -gt $deadline) { throw 'Emulator did not finish booting within 3 minutes.' }
    Start-Sleep -Seconds 2
} while ($true)

& $adb -s $serial install -r $apk
if ($LASTEXITCODE -ne 0) { throw 'APK installation failed.' }
& $adb -s $serial shell am start -n 'app.kwil.flutter/.MainActivity'

