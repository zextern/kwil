# Kwil

![Kwil — A focused offline text editor](assets/kwil_feature_graphic.png)

**[Get Kwil on Google Play](https://play.google.com/store/apps/details?id=app.kwil.flutter)** · [Explore features and screenshots](https://zextern.github.io/kwil/kwil.html)

Kwil is an offline Flutter text/code editor for Android. It keeps the app focused on opening and editing local text files, managing a folder, and a few basic preferences.

## Features

- Open one or more files into tabs; create a blank tab with **+**.
- Dirty tabs show `*`. Double-tap or long-press a tab title to rename it inline.
- Clean tabs close immediately. Dirty tabs prompt **Save**, **Don't Save**, or **Cancel**. Closing the final tab opens a fresh blank tab.
- Save over the current path or use **Save To…** to choose a location and filename.
- Browse folders, create files/folders, rename items, and delete with confirmation.
- Basic literal find and replace-all.
- Editor shortcut row for paired brackets, quotes, and common code symbols.
- Recent files and folders, with an optional handoff to open a shared-storage file's folder in Termux.
- Three themes (Dark, Nord, Light), font size, and autosave.
- Maximum of ten open tabs. File reads are limited to 2 MiB per file.

The editor uses Flutter's `TextField` and `TextEditingController`; it does not compile or run source code. Text is edited without remote syntax services. Open tabs and session text stay stored locally until the user closes each tab. Recent folders are limited to eight entries.

## Offline and permissions

There are no backend calls or network dependencies. Android Save To uses the system document picker and keeps the selected document URI for later writes. File and folder access uses the Android storage/file picker APIs. Binary and oversized files are rejected as text.

## Play Store and support links

- Privacy policy: <https://zextern.github.io/kwil/>
- Project website: <https://github.com/zextern/kwil>
- Support and privacy enquiries: <https://github.com/zextern/kwil/issues>

See [PLAY_STORE.md](PLAY_STORE.md) for the Play Console URLs and fields. The support email must be supplied by the developer in Play Console; it is intentionally not published in this repository.

## Project layout

```text
lib/
  main.dart                    App setup and theme binding
  models/models.dart           Open file and folder entry models
  pages/
    main_shell.dart            Three-screen navigation and tab/session state
    files_page.dart             Folder browser and file operations
    editor_page.dart            Multi-tab text editor
    settings_page.dart          Theme and editor preferences
  services/
    file_service.dart           File picker and local file operations
    settings_service.dart       Local preferences/session persistence
  theme/app_theme.dart          Dark, Nord, and Light palettes
  widgets/common_widgets.dart   Small shared empty-state widget
android/                        Android app and document-provider bridge
```

## Build

Install Flutter and Android SDK tooling, then run from this directory:

```powershell
flutter pub get
flutter run
```

Build an APK:

```powershell
flutter build apk --release --split-per-abi
```

Flutter writes architecture-specific APKs under `build/app/outputs/flutter-apk/`.
