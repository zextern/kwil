# Kwil: app behavior and architecture

Kwil is an offline-first Flutter editor for local text and source files. It is intentionally limited to three screens: **Files**, **Editor**, and **Settings**. It does not include a backend, project/template system, snippets, preview, code execution, or syntax-highlighting service.

## Main flow

1. **Files** lets the user choose a folder, browse recent folders, and manage its contents.
2. A file opened from Files, or selected through the editor's multi-file picker, becomes an editor tab.
3. **Editor** keeps up to ten files open. A plus button creates a blank tab; the folder button opens multiple files.
4. **Settings** adjusts theme, font size, and autosave.

The bottom navigation is hidden while the keyboard is open. The app opens with a blank editor tab ready even if there is no previous session.

## Editor behavior

The editor uses Flutter's standard multiline `TextField` with one `TextEditingController` per currently open tab. It creates the active controller lazily and disposes controllers after their tabs close. No third-party editor, language parser, or highlighter is loaded.

- Tabs show the filename, or **Blank** for an unnamed document. `*` marks unsaved edits.
- Double-tap or long-press the tab title to edit its name inline. Submit from the keyboard or use the check control to finish.
- Clean tabs close immediately.
- Dirty tabs ask **Save**, **Don't Save**, or **Cancel**. A failed/cancelled save leaves the tab open.
- Closing the final tab automatically creates a blank tab.
- The soft open-tab limit is ten to bound controller and buffer memory.
- Find moves to the next/previous literal match. Replace all performs a literal string replacement.
- Font size is configurable. The editor is monospaced and displays plain text.
- A bottom shortcut row inserts paired brackets and quotes, shell forms such as `$()` and `${}`, a tab character, redirects, pipes, and common operators. The cursor stays inside a pair; when text is selected, tapping a pair wraps the selection.
- Read-only files can be inspected and saved to a different location, but cannot be overwritten in place.

## File and folder operations

The **Files** screen starts with a folder picker, up to eight recent folders, and up to eight recent files. Selecting a folder loads its direct children, with folders first and names sorted case-insensitively. Tap folders to navigate. Use the top folder button to choose a different root; refresh reloads the current listing.

With a folder open, the plus button creates an empty file or a directory. Long-press an entry for **Open**, **Rename**, or **Delete** (Open applies to files). Delete always asks for confirmation. The list shows folders and only supported file formats. Files are opened as text; binary data and files larger than 2 MiB are rejected.

The editor's system file picker supports multi-select and requests any file. Each selected item still passes through text/binary and size validation. `FileService` handles local paths, UTF-8/UTF-16 decoding, file writes, directory listing, creation, rename, and deletion.

On Android, file selection and **Save To…** use system document pickers. Folder browsing uses `ACTION_OPEN_DOCUMENT_TREE` and Android's Storage Access Framework (SAF) APIs to list, create, rename, delete, read, and write items within the selected tree. Persistable access is kept for selected folders and files. The app does not request broad or all-files storage permissions. Local filesystem paths use Dart `File` operations on desktop platforms.

## Save, autosave, and dirty state

- **Save** writes the active buffer to its current path. A new blank tab has no path, so Save opens the document picker.
- **Save To…** always asks for a new location and name. Saving a blank tab first asks for a supported filename with an extension, such as `notes.txt` or `draft.md`.
- Successful saves update `savedText`, which clears the tab's `*` marker.
- With autosave enabled, ordinary named writable files save after three seconds without edits. New blank buffers do not open a save picker automatically; their text is captured in the session snapshot.
- Session snapshots are debounced and stored with SharedPreferences. Closing tabs removes them from the next snapshot.
- Open tabs and their saved or unsaved text are restored on launch. Closing a tab removes it from the saved session.
- Session text snapshots are capped at about 1.8 million characters in total to keep app preferences bounded. If a snapshot exceeds the cap, that tab's content falls back to the underlying saved file on restore.

## Settings

The settings include:

| Setting | Default | Behavior |
| --- | --- | --- |
| Theme | Dark | Choose Dark, Nord, or Light. |
| Font size | 15 px | Set editor text size between 11 and 24 px. |
| Autosave | On | Write named writable files after three idle seconds. |

Preferences, recent-folder paths, and open-tab session snapshots are stored locally using SharedPreferences. Tabs remain open between launches until explicitly closed.

## Offline and data handling

The app makes no HTTP requests and declares no Internet permission. Source files are not uploaded. File contents reside in active editor controllers and in the local session snapshot until their tabs are closed. File reads are limited to 2 MiB each and the app refuses data that looks binary. Android automatic backup is disabled for the app's private preferences and session data.

Android file access uses SAF-granted URIs from the platform picker. Save To accesses the chosen document through its system document provider URI; Kwil does not declare storage or Internet permissions.

Files in shared Android storage have an optional **Open file folder in Termux** toolbar action. Before each handoff, Kwil explains setup and asks for confirmation. Users must enable `allow-external-apps=true` in `~/.termux/termux.properties`, grant Kwil Android's **Run commands in Termux environment** permission, and allow Termux shared-storage access when needed (`termux-setup-storage`). Kwil then sends the folder path and asks Termux to start a bash shell there; it does not send file contents or run a command from the file. The permission can run commands in Termux, so users should grant it only if they trust Kwil. Files in app-private storage or providers that do not expose a shared-storage path cannot be handed off.

## Project structure

```text
lib/
  main.dart                    Flutter startup, system bars, app theme
  models/models.dart           Open-file and filesystem-entry state
  pages/
    main_shell.dart            Three-screen navigation, tabs, close/save flow, sessions
    files_page.dart             Folder browser and filesystem actions
    editor_page.dart            Text controllers, tabs, find/replace, save/rename
    settings_page.dart          Minimal editor preferences
  services/
    file_service.dart           File picker, text validation, filesystem, Save To bridge
    settings_service.dart       Preferences, recent folders, session snapshot
  theme/app_theme.dart          Dark, Nord, Light palettes and Material theme
  widgets/common_widgets.dart   Shared folder empty state
android/app/src/main/
  AndroidManifest.xml           App label, storage access, text-file Open With types
  kotlin/app/kwil/flutter/
    MainActivity.kt             Android document-provider bridge
```

## Dependencies

Runtime dependencies are deliberately limited to:

- Flutter SDK
- `file_picker` for selecting files and directories
- `shared_preferences` for small local settings/session data

The former networking, WebView, code-editor/highlighting, SVG, path-provider, internationalization, and UUID dependencies have been removed.

## Build

From this project directory:

```powershell
flutter pub get
flutter run
```

Build smaller architecture-specific release APKs:

```powershell
flutter build apk --release --split-per-abi
```

APK output is in `build/app/outputs/flutter-apk/`.
