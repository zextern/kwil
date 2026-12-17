# Kwil Play Console links

Use these public URLs after the repository is published:

| Play Console field | Value | Required? |
| --- | --- | --- |
| Privacy policy | <https://zextern.github.io/kwil/> | Required for the Play Console policy declaration |
| App website | <https://github.com/zextern/kwil> | Optional, recommended |
| Support website | <https://github.com/zextern/kwil/issues> | Optional, recommended |

The app's support email is required for the store listing. Enter an email address you control in Play Console; it is not included in this public source repository.

## App identity

- Store/app name: Kwil
- Android application ID: `app.kwil.flutter`
- Current version: `1.0.6` (version code `7`)

## Store graphics

- App icon: `assets/kwil_play_store_icon.png` (512 × 512 PNG)
- Feature graphic: `assets/kwil_feature_graphic.png` (1024 × 500 PNG)
- Phone screenshots: `store-assets/screenshots/`

Check the final release bundle and its included dependencies before submitting Play Console declarations. The privacy and Data safety answers must match the exact bundle being submitted.

## Update 1.0.6

Upload the signed `build/app/outputs/bundle/release/app-release.aab` to a new release on the existing production track. Confirm version code 7 is higher than all codes already uploaded to Play Console. Publish the updated `docs/index.html` to GitHub Pages before submitting the release.

Release notes for en-GB

```text
Added recent files and folders to the Files screen.
Open a file’s folder in Termux with optional setup and permission guidance.
```

The optional Termux action sends the selected shared-storage folder path to Termux after confirmation. Review the Data safety and privacy declarations for this behaviour and any changes to dependencies. The app stores recent references and session content locally.
