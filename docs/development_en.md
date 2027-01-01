English | [日本語](development.md)

# Developer Guide

This document is for developers. See [README](../README_en.md) for the user-facing overview and features.

## Requirements

- **Flutter** — The version is pinned in [`.fvmrc`](../.fvmrc). CI uses the same version.
- **Rust** (rustup) — Used to build vodozemac.
- **When building for Android** — The required SDK, JDK, and NDK are summarized in [Android](#android).

If you use [FVM](https://fvm.app/), first install the pinned version with `fvm install`, then replace `flutter` with `fvm flutter` and `dart` with `fvm dart` in the commands below.

## Getting the code and running it

```sh
flutter pub get
flutter run -d linux --dart-define=MV_BUILD_CHANNEL=debug "--dart-define=MV_APP_NAME=Sardry Debug"  # 開発用に起動
```

## Build channels and app IDs

The display name, app ID, and artifact names differ per build channel. On desktop, the environment variable `SARDRY_CHANNEL` (`release` / `nightly` / `debug`) switches the native display name and app ID, and `--dart-define=MV_BUILD_CHANNEL=...` is passed to Dart (the display name is derived from `MV_BUILD_CHANNEL`, but can be overridden with `--dart-define=MV_APP_NAME=...`). If unspecified, on Linux it is `debug` when `CMAKE_BUILD_TYPE` is `Debug` and `release` otherwise. With the Windows multi-config generator, if unspecified, it is debug when the build configuration is `Debug` and release otherwise.

| Channel | Display name | App ID | Artifact name | Debian package | Command |
| --- | --- | --- | --- | --- | --- |
| release | `Sardry` | `com.tomadoi.app.sardry` | `sardry` | `sardry` | `/usr/bin/sardry` |
| nightly | `Sardry Nightly` | `com.tomadoi.app.sardry.nightly` | `sardry-nightly-*` | `sardry-nightly` | `/usr/bin/sardry-nightly` |
| debug | `Sardry Debug` | `com.tomadoi.app.sardry.debug` | `sardry-pr-*` | `sardry-debug` | `/usr/bin/sardry-debug` |

The executable name on Linux / Windows is fixed to `sardry` (`sardry.exe` on Windows) for all channels for compatibility with the Flutter tool. Channels are distinguished by app ID, display name, and artifact name. In the Debian package, the bundle is placed in `/usr/lib/<package>/` and a relative symlink is created from `/usr/bin/<command>`.

## Linux

Required packages on Ubuntu / Debian:

```sh
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev \
  libjsoncpp-dev libayatana-appindicator3-dev libnotify-dev libpulse-dev \
  libkeybinder-3.0-dev libsqlite3-dev liblzma-dev
# 日本語・絵文字フォント（入っていない場合）
sudo apt install fonts-noto-cjk fonts-noto-color-emoji

flutter build linux --release --dart-define=MV_BUILD_CHANNEL=release "--dart-define=MV_APP_NAME=Sardry"
# → build/linux/x64/release/bundle/（バイナリは sardry）

SARDRY_CHANNEL=nightly flutter build linux --release \
  --dart-define=MV_BUILD_CHANNEL=nightly "--dart-define=MV_APP_NAME=Sardry Nightly"
# → 表示名は Sardry Nightly、アプリ ID は com.tomadoi.app.sardry.nightly
```

If the build fails with `cannot copy file to /usr/local/...`, delete `build/linux` and build again.

### Debian packages (.deb)

`linux/packaging/build-deb.sh` lets you create a `.deb` from the Flutter Linux bundle. It requires `dpkg-dev` (`dpkg-shlibdeps`) and `dpkg` (`dpkg-deb`). Dependencies are computed by `dpkg-shlibdeps` in the build environment, so use it with a binary built in a Debian 12 (bookworm) container.

```sh
linux/packaging/build-deb.sh \
  --channel debug \
  --version 1.0.0+1 \
  --bundle build/linux/x64/release/bundle \
  --output .
# → ./sardry-debug_1.0.0+1-1_amd64.deb
```

The arguments are `--channel` (`release` / `nightly` / `debug`, environment variable `SARDRY_CHANNEL`), `--version` (`MV_BUILD_VERSION_NAME`), `--bundle` (`SARDRY_BUNDLE_DIR`), `--arch` (`DEB_ARCH`, default `dpkg --print-architecture`), and `--output` (`SARDRY_OUTPUT_DIR`, default repository root). The Debian version is `<version>-1`, and the filename is `<package>_<version>-1_<arch>.deb`. `Architecture` is `amd64` or `arm64`.

The package contains the following:

- The whole bundle (`sardry`, `data/`, `lib/`) placed in `/usr/lib/<package>/`
- A relative symlink from `/usr/bin/<command>` to `../lib/<package>/sardry`
- The desktop entry `/usr/share/applications/<app ID>.desktop` (`Name` / `Exec` / `Icon` / `StartupWMClass` per channel)
- The icon `/usr/share/icons/hicolor/256x256/apps/<app ID>.png`
- `copyright` (AGPL-3.0, referencing `/usr/share/common-licenses/AGPL-3`), `NOTICE`, `Apache-2.0.txt` (attribution and full license text for code derived from matrix-js-sdk), and `changelog.Debian.gz`

Because package name, command, install location, and app ID differ per channel, release / nightly / debug can be installed side by side in the same environment. Data directories are also separated by GApplication app ID.

In an environment with a session D-Bus, a second launch brings the existing instance's window to the front and exits (it does not open the same DB twice). Without D-Bus, instances are not single-instanced. Before running `flutter run -d linux`, terminate any running instance.

## Android

Android SDK Platform 37 (`compileSdk`), JDK 17, and the NDK are required. Also add the Rust targets:
`rustup target add aarch64-linux-android x86_64-linux-android`

Android has three product flavors: `prod` (for release), `nightly`, and `pr` (for the PR / debug channel). The `pr` flavor has app ID `.debug` and display name `Sardry Debug` (the flavor is named `pr` to avoid a name collision with the buildType `debug`). Local development debug builds can also be made by combining the `prod` flavor with the debug build type; the build type suffix makes the ID `.debug`.

Because flavors are added, `--flavor` is mandatory on Android. Running `flutter run` or `flutter build apk` without `--flavor` fails because Flutter cannot find the APK. `default-flavor` is not set because it also affects Linux / Windows build output paths.

```sh
# 端末で開発用に起動（--flavor 必須）
flutter run -d <device> --flavor prod \
  --dart-define=MV_BUILD_CHANNEL=debug
```

```sh
# ローカル開発用デバッグビルド（ID: com.tomadoi.app.sardry.debug、表示名: Sardry Debug）
flutter build apk --debug --flavor prod \
  --target-platform android-arm64,android-x64 \
  --dart-define=MV_BUILD_CHANNEL=debug "--dart-define=MV_APP_NAME=Sardry Debug"

# PR／デバッグチャンネルのリリースビルド（ID: com.tomadoi.app.sardry.debug、表示名: Sardry Debug）
# SARDRY_CHANNEL=debug を指定すると、リリース鍵が設定されていてもデバッグ鍵で署名されます
SARDRY_CHANNEL=debug flutter build apk --release --flavor pr --split-per-abi \
  --target-platform android-arm64,android-x64 \
  --dart-define=MV_BUILD_CHANNEL=debug "--dart-define=MV_APP_NAME=Sardry Debug"

# リリース（ID: com.tomadoi.app.sardry、表示名: Sardry）
flutter build apk --release --flavor prod --split-per-abi \
  --target-platform android-arm64,android-x64 \
  --dart-define=MV_BUILD_CHANNEL=release "--dart-define=MV_APP_NAME=Sardry"

# Nightly（ID: com.tomadoi.app.sardry.nightly、表示名: Sardry Nightly）
flutter build apk --release --flavor nightly --split-per-abi \
  --target-platform android-arm64,android-x64 \
  --dart-define=MV_BUILD_CHANNEL=nightly "--dart-define=MV_APP_NAME=Sardry Nightly"
# → build/app/outputs/flutter-apk/
```

In CI, artifact filenames include the version.

- Android APK: `sardry-v<version>-<abi>.apk` (`sardry-v<version>.apk` without ABI splitting). Examples: `sardry-v2026.12.17+123-arm64-v8a.apk`, and without ABI splitting `sardry-v1.0.0+1.apk`
- Linux: `sardry-v<version>-linux-x64.tar.gz` and `sardry-v<version>-linux-arm64.tar.gz`. Example: `sardry-v2026.12.17+123-linux-x64.tar.gz`
- Debian: `<package>_<version>-1_<arch>.deb` (`arch` is `amd64` or `arm64`; the package is `sardry` for release, `sardry-nightly` for nightly, and `sardry-debug` for debug). Examples: `sardry-nightly_2026.12.17+123-1_amd64.deb`, `sardry-debug_1.0.0+1-1_arm64.deb`
- Windows: `sardry-v<version>-windows-x64.zip`. Example: `sardry-v2026.12.17+123-windows-x64.zip`

### Release signing

Distribution APKs (`prod` / `nightly` flavor release builds) are signed with a release key stored in GitHub Actions Secrets. Keys and passwords are not committed to the repository.

| Secret name | Required | Contents |
| --- | --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Required | The release Keystore (PKCS12) encoded as base64 |
| `ANDROID_KEYSTORE_PASSWORD` | Required | Keystore password |
| `ANDROID_KEY_ALIAS` | Required | Key alias (e.g. `sardry`) |
| `ANDROID_KEY_PASSWORD` | Required | Key password (same as the store password for PKCS12) |
| `ANDROID_CERT_SHA256` | Optional (strongly recommended) | SHA-256 fingerprint of the certificate. When set, CI verifies the signature |

See [Android release signing configuration](android-release-signing_en.md) for creating keys and registering Secrets. Register Secrets in the repository that runs CI. Note that they are also passed to branch PRs in the same repository, so manage write permissions carefully.

For local release builds, prepare `android/key.properties` (specify `storeFile` as an absolute path; on Windows use `/` as in `C:/keys/release.keystore`).

```properties
storeFile=/absolute/path/to/release.keystore
storePassword=********
keyAlias=sardry
keyPassword=********
```

When switching from a build signed with the debug key, you need to uninstall once. Builds after the switch can be updated by overwriting.

## Windows

Visual Studio 2022 (Desktop development with C++) is required.

```sh
flutter build windows --release --dart-define=MV_BUILD_CHANNEL=release "--dart-define=MV_APP_NAME=Sardry"
# → build/windows/x64/runner/Release/（バイナリは sardry.exe）

$env:SARDRY_CHANNEL = "nightly"
flutter build windows --release --dart-define=MV_BUILD_CHANNEL=nightly "--dart-define=MV_APP_NAME=Sardry Nightly"
# → 表示名は Sardry Nightly、アプリ ID は com.tomadoi.app.sardry.nightly
```

## Tests

```sh
git ls-files -z -- '*.dart' | xargs -0 dart format --output=none --set-exit-if-changed  # 整形チェック
git ls-files -z -- '*.dart' | xargs -0 dart format                                  # 整形する
flutter analyze
flutter test                                              # 単体テスト
xvfb-run -a flutter test integration_test -d linux        # 統合テスト（メモリ上のデモサーバーを使う）
```

To inspect the screens with demo data:

```sh
flutter run -d linux -t integration_test/demo_main.dart
```

## CI workflows

There are four GitHub Actions workflows with triggers by purpose, plus one shared reusable workflow.

| Workflow | Trigger | Contents |
| --- | --- | --- |
| [`build-pr.yaml`](../.github/workflows/build-pr.yaml) | Pull request, manual | Checks and PR builds (artifacts are `sardry-pr-*`). Does not create a GitHub Release. |
| [`build-nightly.yaml`](../.github/workflows/build-nightly.yaml) | Push to `main`, manual | Checks and Nightly builds (artifacts are `sardry-nightly-*`). Replaces the `nightly` release on pushes to `main`. |
| [`bump-release.yaml`](../.github/workflows/bump-release.yaml) | Manual (with version name input) | Creates a bump PR that updates `pubspec.yaml` and triggers `build-pr.yaml` via `workflow_dispatch`. |
| [`build-release.yaml`](../.github/workflows/build-release.yaml) | Automatic after PR merge, manual on `main` | Checks and release builds (artifacts are `sardry-release-*`). Creates the `v<full version>` tag and a GitHub Release. |
| [`publish-fdroid.yaml`](../.github/workflows/publish-fdroid.yaml) | Reusable workflow (called from `build-nightly.yaml` / `build-release.yaml`) | Combines the latest arm64-v8a APKs of the release and Nightly channels into the F-Droid Repository and publishes it to GitHub Pages. |

### PR builds (build-pr.yaml)

- `analyze-test` runs the `dart format` formatting check, `flutter analyze`, `flutter test`, and integration tests (xvfb).
- `build-linux` uses a matrix of `ubuntu-24.04` (x64) and `ubuntu-24.04-arm` (arm64), both building inside a `debian:bookworm` container. It creates tar.gz and `.deb` targeting Debian 12's glibc 2.36. For x64 it uses `subosito/flutter-action@v2`; for arm64, since the official Linux SDK is x64-only, it git clones the tag from `.fvmrc`, bootstraps `bin/flutter`, and caches it with `actions/cache`.
- `verify-deb` uses `build-linux` artifacts and runs `apt-get install` on the `.deb` in a matrix of Debian `bookworm` / `trixie` × `x64` / `arm64` to verify dependency resolution. It verifies with `ldd` that the executable and bundled libraries have no unresolved dependencies, and checks the desktop entry (`desktop-file-validate`), symlinks, icon, and `copyright`.
- `build-android` and `build-windows` build with `--release`. PR builds are not debug-mode builds; they are release builds with the debug channel's identity (display name `Sardry Debug`, app ID `com.tomadoi.app.sardry.debug`). Android signs the `pr` flavor release build with the debug key. It does not use the release key.
- Artifact names are `sardry-pr-linux-x64` and `sardry-pr-linux-arm64` for Linux, `sardry-pr-android` for Android, and `sardry-pr-windows-x64` for Windows (distinguished from Nightly's `sardry-nightly-*`). Each Linux Artifact contains `sardry-v<version>-linux-<arch>.tar.gz` and `sardry-debug_<version>-1_<debarch>.deb`. Android contains `sardry-v<version>-<abi>.apk`, and Windows contains `sardry-v<version>-windows-x64.zip`.
- Android is a release build with `--flavor pr --split-per-abi --target-platform android-arm64,android-x64`, and `SARDRY_CHANNEL=debug` ensures it is always signed with the debug key even if a release key exists. The ABIs built are `arm64-v8a` and `x86_64`. APKs are renamed to `sardry-v<version>-<abi>.apk` before upload.
- It does not count commits and uses the `pubspec.yaml` value (currently `1.0.0+1`) as the version as-is. It does not pass `--build-name` / `--build-number`, and embeds the `pubspec.yaml` value as `MV_BUILD_VERSION_NAME` for display.
- Because it passes `MV_BUILD_CHANNEL=debug` and `MV_APP_NAME=Sardry Debug`, PR builds neither check for updates nor notify.

### Nightly builds (build-nightly.yaml)

- On every push to `main`, it builds Nightly for Linux, Android, and Windows and replaces the [`nightly`](https://github.com/sardry-dev/sardry/releases/tag/nightly) prerelease on GitHub Releases. No GitHub login is required to download. Linux builds x64 / arm64 inside a `debian:bookworm` container like PR builds, and creates tar.gz and `.deb`.
- The contents of `analyze-test` are the same as for PR builds. When it passes, each build job runs in parallel, and finally `publish-nightly` collects the artifacts and replaces the `nightly` release.
- After `publish-nightly` publishes `nightly`, `publish-fdroid` calls the reusable workflow `publish-fdroid.yaml`, which combines the current Nightly arm64-v8a APK with the latest arm64-v8a APK of the other channel (release) in the same F-Droid Repository and publishes it to GitHub Pages. If no release exists yet, only Nightly is published. See [F-Droid Repository setup](fdroid-repo_en.md) for the detailed mechanism and initial setup.
- Artifact names are `sardry-nightly-linux-x64` and `sardry-nightly-linux-arm64` for Linux, `sardry-nightly-android` for Android, and `sardry-nightly-windows-x64` for Windows. Each Linux Artifact contains `sardry-v<version>-linux-<arch>.tar.gz` and `sardry-nightly_<version>-1_<debarch>.deb`. Since `publish-nightly` gathers all Artifacts into `dist/` and attaches `dist/*` to the release, `.deb` files are also published as-is. Android is a release build with `--flavor nightly --split-per-abi --target-platform android-arm64,android-x64`, and the ABIs built are `arm64-v8a` and `x86_64`. It is signed and verified with the existing release key. APKs are `sardry-v<version>-<abi>.apk`, and Windows is `sardry-v<version>-windows-x64.zip`.
- Installation verification of `.deb` is performed by `verify-deb` in PR builds.

### Release builds (bump-release.yaml / build-release.yaml)

- When run manually (`workflow_dispatch`) with a `MAJOR.MINOR.PATCH` version name (e.g. `1.0.0`, no leading zeros, without `+N`), `bump-release.yaml` reads `version: X.Y.Z+N` from `pubspec.yaml` on `main` and the largest build number among existing `v*` tags, then computes the full version `X.Y.Z+<build>` using the larger build number plus one. A requested `X.Y.Z` older than the current one fails, while the same `X.Y.Z` is allowed and only increments the build number. It cannot run outside `main`. It fails if the `v<full version>` tag already exists or if another open PR has a `release/*` head branch. If the `release/v<full version>` branch already exists, it is reused only when there is exactly one open PR with that head branch and the branch's version matches the requested version; otherwise the run fails.
- `bump-release.yaml` creates the `release/v<full version>` branch, commits the update to the `version:` line in `pubspec.yaml`, and opens a PR to `main`. Because a PR created with the GitHub Actions `GITHUB_TOKEN` does not trigger `pull_request` events, it explicitly starts PR checks with `gh workflow run build-pr.yaml --ref <branch>`. Whether this satisfies required branch protection checks depends on the repository settings.
- For `bump-release.yaml` to create a PR with `GITHUB_TOKEN`, enable **Allow GitHub Actions to create and approve pull requests** under **Settings > Actions > General** in the repository. If PR creation fails, the created branch is deleted. If an open PR for the same branch already exists, PR creation is skipped and only the PR check dispatch is retried.
- `build-release.yaml` runs when a PR to `main` is merged (only merged PRs whose head branch matches `release/v<full version>` and whose head repository is the same repository), and on manual `workflow_dispatch` runs on `main` (to release the current version on `main`). Manual runs fail outside `main`. For a merged PR, the `closed` event has `GITHUB_REF` set to `refs/heads/main`, so deployment succeeds even with the default `github-pages` environment rule that allows only `main`.
- `validate` checks the version format in `pubspec.yaml`, that the tag does not exist, and that the build number is larger than the largest build number among existing `v*` tags for the target commit (the merge commit for PRs, or the `main` commit for manual runs). After `analyze-test`, it builds Linux (x64 / arm64 in `debian:bookworm`, tar.gz and `.deb`), Android (`prod` flavor, signed with the release key), and Windows (zip). Each build job checks out the target commit and does not rewrite `pubspec.yaml` (it uses the already bumped value from the PR).
- `verify-deb` installs and verifies the `.deb` on Debian `bookworm` / `trixie` × `x64` / `arm64`, just like PR builds.
- Artifact names are `sardry-release-linux-x64` and `sardry-release-linux-arm64` for Linux (`sardry-v<version>-linux-<arch>.tar.gz` and `sardry_<version>-1_<debarch>.deb`), `sardry-release-android` for Android (`sardry-v<version>-<abi>.apk`), and `sardry-release-windows-x64` for Windows (`sardry-v<version>-windows-x64.zip`).
- When everything succeeds, `publish-release` gathers the artifacts into `dist/`, generates release notes with up to 50 changes since the previous `v*` tag (or all commits if there is no previous tag), rechecks that the tag does not exist, creates and pushes an annotated tag `v<full version>`, and creates a GitHub Release with `gh release create` (not a prerelease). If `gh release create` fails, the created tag is deleted as a rollback.
- After `publish-release` succeeds, `publish-fdroid` calls the reusable workflow `publish-fdroid.yaml`, which combines the current release arm64-v8a APK with the latest arm64-v8a APK of the other channel (Nightly) in the same F-Droid Repository and publishes it to GitHub Pages. If Nightly does not exist yet, only the release is published.
- If any build or verification fails, `publish-release` does not run, so no tag or GitHub Release is created. Only release-targeted runs are serialized with `concurrency` (`group: release`); ordinary PR closes use a separate group and do not cancel a waiting release. A running release is never cancelled.

### Version and build number

- Only Nightly uses the commit count as the build number.
  - `build-name` is the JST (Asia/Tokyo) date `YYYY.MM.DD` (`TZ=Asia/Tokyo date +%Y.%m.%d`)
  - `build-number` is `git rev-list --count HEAD`
  - The version string is `YYYY.MM.DD+<commit count>`
- The `prepare` job fetches the full history (`fetch-depth: 0`) and computes the date and commit count once, sharing them with each build job and `publish-nightly`.
- PR builds do not count commits and use the `pubspec.yaml` version as-is. For release builds, `bump-release.yaml` automatically increments `+N` in `pubspec.yaml`, and `build-release.yaml` uses the merged `pubspec.yaml` version as-is. Only Nightly uses the commit count.

### Replacing the nightly release

- When pushes happen in succession, the newer one replaces the older. The job that publishes nightly is serialized with `concurrency`, and if a new push arrives, the old publish process is cancelled.
- Even if a build of an older commit finishes later, it does not overwrite `nightly` with the old build. If the published `nightly` tag already contains that commit or a later one, that build is not published.
- Along with the artifacts, `nightly.json` is placed in the release. `nightly.json` contains `version` (`YYYY.MM.DD+<commit count>`), `build` (commit count), `commit`, `title` (the first line of the commit), and `created_at`. The app reads this file to notify about new builds.
- Release notes include the changes since the previous Nightly (the first line of each commit, excluding merge commits, up to 50 entries).

### Embedding build information

CI embeds build information via `--dart-define`. Nightly also passes the same values to `--build-name` / `--build-number`.

| Variable | Contents |
| --- | --- |
| `MV_BUILD_CHANNEL` | Build channel (`nightly` / `debug` / `release`; unspecified means a development build) |
| `MV_APP_NAME` | Display name (`Sardry` / `Sardry Nightly` / `Sardry Debug`) |
| `MV_BUILD_VERSION_NAME` | Version name (Nightly is `YYYY.MM.DD+<commit count>`; release builds use the bumped `pubspec.yaml` version; PR builds / debug use the `pubspec.yaml` value) |
| `MV_BUILD_NUMBER` | Build number (Nightly only; commit count on main. Not passed for release builds) |
| `MV_BUILD_SHA` | SHA of the built commit |
| `MV_BUILD_REPO` | Repository (`owner/name`) |

Update checks are performed only by builds with `MV_BUILD_CHANNEL=nightly`. Builds made locally with `flutter build` / `flutter run` become "development builds" and, like PR builds, do not check for updates. Builds made by a fork's CI check the `nightly` in the fork's repository.

## Related documents

- [Android release signing configuration](android-release-signing_en.md)
