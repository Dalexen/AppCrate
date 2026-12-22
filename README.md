# AppCrate

AppCrate is a native Mac app that turns `.app` files into one `.pkg` installer. Drag apps in, check the settings, and choose **Create Package**.

**[Website](https://appcrate.pages.dev)** · **[Download](https://github.com/Dalexen/AppCrate/releases/latest)**

![The AppCrate window](site/screenshot.jpg)

## Download

| File | For |
| --- | --- |
| `AppCrate-universal.zip` | Any Mac |
| `AppCrate-apple-silicon.zip` | Macs with M-series chips |
| `AppCrate-intel.zip` | Intel Macs |

AppCrate needs macOS 13 or later. It uses Liquid Glass on macOS 26 and standard materials on earlier versions.

The app is not notarized, so macOS blocks it the first time. To allow it, open it once, then go to **System Settings → Privacy & Security** and choose **Open Anyway**.

## What it does

- Accepts apps dropped on the window or the Dock icon, or chosen from a list.
- Shows each app's version, processor support and size, and warns about App Store and unsigned apps.
- Lets people choose which apps to install, if you allow it.
- Sets the installer's macOS and processor requirements from the apps inside.
- Avoids replacing a newer app with an older one, unless you allow it.
- Signs the package if you have a Developer ID Installer certificate.
- Remembers your list and settings.

## Good to know

- Apps built into macOS can't be packaged.
- App Store apps may not open on a Mac that uses a different Apple Account.
- Packages include the apps only, not their settings or helper files stored elsewhere.
- Other Macs warn about unsigned packages. AppCrate can sign a package but doesn't notarize it.
- Check that each app's licence lets you redistribute it.

## Build it yourself

You need Xcode 26 or later.

```bash
# Run the tests.
swift test
# Build the Apple silicon, Intel and universal apps into dist/.
scripts/build-app.sh 1.0.0
```

Set `SIGN_IDENTITY` to sign with your own Developer ID Application certificate.

## How the code is organised

| Path | Contents |
| --- | --- |
| `Sources/AppCrateCore` | Reads apps and builds packages with `pkgbuild` and `productbuild` |
| `Sources/AppCrate` | The SwiftUI interface |
| `Tests` | Tests, including one that builds and unpacks a real package |
| `Resources` | The app's icon and `Info.plist` |
| `scripts` | The release build |
| `site` | The website |

Every line of code has a comment, except lines that only close a block and formats that don't allow comments, such as JSON.

## Licence

[MIT](LICENSE)
