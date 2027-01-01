[English](development_en.md) | 日本語

# 開発者向けガイド

このドキュメントは開発者向けです。利用者向けの概要や機能は [README](../README.md) を参照してください。

## 必要なもの

- **Flutter** — バージョンは [`.fvmrc`](../.fvmrc) で固定しています。CI も同じバージョンを使います。
- **Rust**（rustup） — vodozemac のビルドに使います。
- **Android をビルドする場合** — 必要な SDK・JDK・NDK は [Android](#android) にまとめています。

[FVM](https://fvm.app/) を使う場合は、先に `fvm install` で固定したバージョンを入れ、以下のコマンドの `flutter` を `fvm flutter` に、`dart` を `fvm dart` に読み替えてください。

## 取得と起動

```sh
flutter pub get
flutter run -d linux --dart-define=MV_BUILD_CHANNEL=debug "--dart-define=MV_APP_NAME=Sardry Debug"  # 開発用に起動
```

## ビルドチャンネルとアプリ ID

表示名・アプリ ID・成果物名はビルドチャンネルごとに分かれています。デスクトップでは環境変数 `SARDRY_CHANNEL`（`release` / `nightly` / `debug`）でネイティブ側の表示名とアプリ ID を切り替え、Dart 側には `--dart-define=MV_BUILD_CHANNEL=...` を渡します（表示名は `MV_BUILD_CHANNEL` から決まりますが、`--dart-define=MV_APP_NAME=...` で上書きもできます）。未指定の場合は Linux では `CMAKE_BUILD_TYPE` が `Debug` なら `debug`、それ以外は `release` です。Windows のマルチ構成ジェネレーターでは未指定時にビルド構成が `Debug` なら debug、それ以外は release になります。

| チャンネル | 表示名 | アプリ ID | 成果物名 | Debian パッケージ | コマンド |
| --- | --- | --- | --- | --- | --- |
| release | `Sardry` | `com.tomadoi.app.sardry` | `sardry` | `sardry` | `/usr/bin/sardry` |
| nightly | `Sardry Nightly` | `com.tomadoi.app.sardry.nightly` | `sardry-nightly-*` | `sardry-nightly` | `/usr/bin/sardry-nightly` |
| debug | `Sardry Debug` | `com.tomadoi.app.sardry.debug` | `sardry-pr-*` | `sardry-debug` | `/usr/bin/sardry-debug` |

Linux / Windows の実行ファイル名は Flutter ツールとの互換性のため全チャンネル `sardry`（Windows は `sardry.exe`）で固定です。チャンネルの区別はアプリ ID・表示名・成果物名で行います。Debian パッケージではバンドルを `/usr/lib/<パッケージ>/` に置き、`/usr/bin/<コマンド>` から相対シンボリックリンクを張ります。

## Linux

Ubuntu / Debian で必要なパッケージ:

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

`cannot copy file to /usr/local/...` と出てビルドが失敗するときは、`build/linux` を消してからビルドし直してください。

### Debian パッケージ (.deb)

`linux/packaging/build-deb.sh` を使うと、Flutter の Linux バンドルから `.deb` を作れます。`dpkg-dev`（`dpkg-shlibdeps`）と `dpkg`（`dpkg-deb`）が必要です。依存パッケージはビルド環境の `dpkg-shlibdeps` で計算するため、Debian 12（bookworm）のコンテナでビルドしたバイナリと合わせて使います。

```sh
linux/packaging/build-deb.sh \
  --channel debug \
  --version 1.0.0+1 \
  --bundle build/linux/x64/release/bundle \
  --output .
# → ./sardry-debug_1.0.0+1-1_amd64.deb
```

引数は `--channel`（`release` / `nightly` / `debug`、環境変数 `SARDRY_CHANNEL`）、`--version`（`MV_BUILD_VERSION_NAME`）、`--bundle`（`SARDRY_BUNDLE_DIR`）、`--arch`（`DEB_ARCH`、既定は `dpkg --print-architecture`）、`--output`（`SARDRY_OUTPUT_DIR`、既定はリポジトリルート）です。Debian バージョンは `<version>-1`、ファイル名は `<パッケージ>_<version>-1_<arch>.deb` になります。`Architecture` は `amd64` または `arm64` です。

パッケージには次のものを含めます。

- バンドル一式（`sardry`、`data/`、`lib/`）を `/usr/lib/<パッケージ>/` に配置
- `/usr/bin/<コマンド>` から `../lib/<パッケージ>/sardry` への相対シンボリックリンク
- デスクトップエントリ `/usr/share/applications/<アプリ ID>.desktop`（`Name` / `Exec` / `Icon` / `StartupWMClass` はチャンネルごと）
- アイコン `/usr/share/icons/hicolor/256x256/apps/<アプリ ID>.png`
- `copyright`（AGPL-3.0、`/usr/share/common-licenses/AGPL-3` を参照）、`NOTICE`、`Apache-2.0.txt`（matrix-js-sdk 由来コードの帰属表示とライセンス全文）と `changelog.Debian.gz`

チャンネルごとにパッケージ名・コマンド・インストール先・アプリ ID が異なるため、release / nightly / debug を同じ環境に並べてインストールできます。データディレクトリも GApplication のアプリ ID ごとに分かれます。

セッション D-Bus がある環境では、2 個目の起動は既存インスタンスのウィンドウを前面化して終了します（同じ DB を二重に開きません）。D-Bus がない環境では単一化されません。`flutter run -d linux` する前に、起動中のインスタンスを終了してください。

## Android

Android SDK Platform 37（`compileSdk`）、JDK 17、NDK が必要です。Rust のターゲットも追加します:
`rustup target add aarch64-linux-android x86_64-linux-android`

Android には `prod`（リリース用）、`nightly`、`pr`（PR／デバッグチャンネル用）の 3 つのプロダクトフレーバーがあります。`pr` フレーバーはアプリ ID が `.debug` になり、表示名は `Sardry Debug` です（buildType の `debug` と名前が衝突するため、フレーバー名は `pr` にしています）。ローカル開発用のデバッグビルドは `prod` フレーバーと debug ビルド種別の組み合わせでも作成でき、ビルド種別のサフィックスで ID が `.debug` になります。

フレーバーを追加しているため、Android では `--flavor` の指定が必須です。`flutter run` や `flutter build apk` を `--flavor` なしで実行すると Flutter が APK を見つけられず失敗します。`default-flavor` は Linux / Windows のビルド出力パスにも影響するため設定していません。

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

CI では成果物のファイル名にバージョンを含めます。

- Android APK: `sardry-v<version>-<abi>.apk`（ABI 分割なしは `sardry-v<version>.apk`）。例: `sardry-v2026.12.17+123-arm64-v8a.apk`、ABI 分割なしは `sardry-v1.0.0+1.apk`
- Linux: `sardry-v<version>-linux-x64.tar.gz` と `sardry-v<version>-linux-arm64.tar.gz`。例: `sardry-v2026.12.17+123-linux-x64.tar.gz`
- Debian: `<パッケージ>_<version>-1_<arch>.deb`（`arch` は `amd64` または `arm64`、パッケージは release が `sardry`、nightly が `sardry-nightly`、debug が `sardry-debug`）。例: `sardry-nightly_2026.12.17+123-1_amd64.deb`、`sardry-debug_1.0.0+1-1_arm64.deb`
- Windows: `sardry-v<version>-windows-x64.zip`。例: `sardry-v2026.12.17+123-windows-x64.zip`

### リリース署名

配布用の APK（`prod` / `nightly` フレーバーのリリースビルド）は GitHub Actions Secrets に保管したリリース鍵で署名します。鍵とパスワードはリポジトリにコミットしません。

| Secret 名 | 必須 | 内容 |
| --- | --- | --- |
| `ANDROID_KEYSTORE_BASE64` | 必須 | リリースキーストア（PKCS12）を base64 にしたもの |
| `ANDROID_KEYSTORE_PASSWORD` | 必須 | キーストアのパスワード |
| `ANDROID_KEY_ALIAS` | 必須 | 鍵のエイリアス（例: `sardry`） |
| `ANDROID_KEY_PASSWORD` | 必須 | 鍵のパスワード（PKCS12 ではストアと同じ） |
| `ANDROID_CERT_SHA256` | 任意（強く推奨） | 証明書の SHA-256 フィンガープリント。設定すると CI が署名を照合します |

鍵の作成と Secrets への登録手順は [Android リリース署名の設定](android-release-signing.md) を参照してください。Secrets は CI を実行するリポジトリに登録します。同一リポジトリのブランチ PR にも渡るため、書き込み権限の管理に注意してください。

ローカルでリリースビルドする場合は `android/key.properties` を用意します（`storeFile` は絶対パスで指定します。Windows では `C:/keys/release.keystore` のように `/` を使います）。

```properties
storeFile=/absolute/path/to/release.keystore
storePassword=********
keyAlias=sardry
keyPassword=********
```

デバッグ鍵で署名したビルドから切り替えるときは、一度だけアンインストールが必要です。切り替え後のビルドは上書きで更新できます。

## Windows

Visual Studio 2022（C++ によるデスクトップ開発）が必要です。

```sh
flutter build windows --release --dart-define=MV_BUILD_CHANNEL=release "--dart-define=MV_APP_NAME=Sardry"
# → build/windows/x64/runner/Release/（バイナリは sardry.exe）

$env:SARDRY_CHANNEL = "nightly"
flutter build windows --release --dart-define=MV_BUILD_CHANNEL=nightly "--dart-define=MV_APP_NAME=Sardry Nightly"
# → 表示名は Sardry Nightly、アプリ ID は com.tomadoi.app.sardry.nightly
```

## テスト

```sh
git ls-files -z -- '*.dart' | xargs -0 dart format --output=none --set-exit-if-changed  # 整形チェック
git ls-files -z -- '*.dart' | xargs -0 dart format                                  # 整形する
flutter analyze
flutter test                                              # 単体テスト
xvfb-run -a flutter test integration_test -d linux        # 統合テスト（メモリ上のデモサーバーを使う）
```

デモデータで画面を確認する場合:

```sh
flutter run -d linux -t integration_test/demo_main.dart
```

## CI ワークフロー

GitHub Actions のワークフローは、トリガーを持つものが用途別に 4 つと、共通の再利用可能ワークフローが 1 つあります。

| ワークフロー | トリガー | 内容 |
| --- | --- | --- |
| [`build-pr.yaml`](../.github/workflows/build-pr.yaml) | Pull Request・手動 | チェックと PR ビルド（成果物は `sardry-pr-*`）。GitHub Release は作りません。 |
| [`build-nightly.yaml`](../.github/workflows/build-nightly.yaml) | `main` への push・手動 | チェックと Nightly ビルド（成果物は `sardry-nightly-*`）。`main` への push で `nightly` リリースを差し替えます。 |
| [`bump-release.yaml`](../.github/workflows/bump-release.yaml) | 手動（バージョン名指定） | `pubspec.yaml` を更新する bump PR を作成し、`build-pr.yaml` を `workflow_dispatch` で起動します。 |
| [`build-release.yaml`](../.github/workflows/build-release.yaml) | PR マージ後自動・`main` に対する手動実行 | チェックとリリースビルド（成果物は `sardry-release-*`）。`v<フルバージョン>` タグを作成し、GitHub Release を作成します。 |
| [`publish-fdroid.yaml`](../.github/workflows/publish-fdroid.yaml) | 再利用可能ワークフロー（`build-nightly.yaml` / `build-release.yaml` から呼び出し） | F-Droid リポジトリにリリース版と Nightly 版の最新 arm64-v8a APK をまとめ、GitHub Pages に公開します。 |

### PR ビルド（build-pr.yaml）

- `analyze-test` で `dart format` の整形チェック・`flutter analyze`・`flutter test`・統合テスト（xvfb）を実行します。
- `build-linux` は `ubuntu-24.04`（x64）と `ubuntu-24.04-arm`（arm64）のマトリクスで、どちらも `debian:bookworm` コンテナ内でビルドします。Debian 12 の glibc 2.36 を対象にした tar.gz と `.deb` を作ります。x64 の Flutter SDK は `subosito/flutter-action@v2`、arm64 は公式の Linux SDK が x64 向けのみのため、`.fvmrc` のタグを git clone して `bin/flutter` をブートストラップし、`actions/cache` でキャッシュします。
- `verify-deb` は `build-linux` の成果物を使い、Debian `bookworm` / `trixie` × `x64` / `arm64` のマトリクスで `.deb` を `apt-get install` して依存解決を確認します。`ldd` で実行ファイルと同梱ライブラリに未解決の依存がないこと、デスクトップエントリ（`desktop-file-validate`）・シンボリックリンク・アイコン・`copyright` を検証します。
- `build-android`・`build-windows` はそれぞれ `--release` でビルドします。PR ビルドはデバッグモードではなく、デバッグチャンネルの識別情報（表示名 `Sardry Debug`、アプリ ID `com.tomadoi.app.sardry.debug`）を持つリリースビルドです。Android は `pr` フレーバーのリリースビルドをデバッグ鍵で署名します。リリース鍵は使いません。
- Artifact 名は Linux が `sardry-pr-linux-x64` と `sardry-pr-linux-arm64`、Android が `sardry-pr-android`、Windows が `sardry-pr-windows-x64` です（Nightly の `sardry-nightly-*` と区別しています）。Linux の各 Artifact には `sardry-v<version>-linux-<arch>.tar.gz` と `sardry-debug_<version>-1_<debarch>.deb` が入ります。Android は `sardry-v<version>-<abi>.apk`、Windows は `sardry-v<version>-windows-x64.zip` です。
- Android は `--flavor pr --split-per-abi --target-platform android-arm64,android-x64` のリリースビルドで、`SARDRY_CHANNEL=debug` によりリリース鍵が存在しても常にデバッグ鍵で署名します。ビルドする ABI は `arm64-v8a` と `x86_64` です。APK は `sardry-v<version>-<abi>.apk` にリネームしてアップロードします。
- コミット数を数えず、バージョンは `pubspec.yaml` の値（現在 `1.0.0+1`）をそのまま使います。`--build-name` / `--build-number` は渡さず、表示用に `pubspec.yaml` の値を `MV_BUILD_VERSION_NAME` として埋め込みます。
- `MV_BUILD_CHANNEL=debug`・`MV_APP_NAME=Sardry Debug` を渡すため、PR ビルドは更新の確認も通知もしません。

### Nightly ビルド（build-nightly.yaml）

- `main` に push されるたびに、Linux・Android・Windows 向けに Nightly をビルドし、GitHub Releases の [`nightly`](https://github.com/sardry-dev/sardry/releases/tag/nightly)（プレリリース）を差し替えます。ダウンロードに GitHub のログインは要りません。Linux は PR ビルドと同じく `debian:bookworm` コンテナ内で x64 / arm64 をビルドし、tar.gz と `.deb` を作ります。
- `analyze-test` の内容は PR ビルドと同じです。それが通ると各ビルドジョブが並行して動き、最後に `publish-nightly` が成果物を集めて `nightly` リリースを差し替えます。
- `publish-nightly` が `nightly` を公開したあと、`publish-fdroid` が再利用可能ワークフロー `publish-fdroid.yaml` を呼び出し、現在の Nightly の arm64-v8a APK ともう一方のチャンネル（リリース版）の最新 arm64-v8a APK を同じ F-Droid リポジトリにまとめて GitHub Pages に公開します。リリース版がまだ無い場合は Nightly のみを公開します。詳しい仕組みと初回設定は [F-Droid リポジトリの設定](fdroid-repo.md) を参照してください。
- Artifact 名は Linux が `sardry-nightly-linux-x64` と `sardry-nightly-linux-arm64`、Android が `sardry-nightly-android`、Windows が `sardry-nightly-windows-x64` です。Linux の各 Artifact には `sardry-v<version>-linux-<arch>.tar.gz` と `sardry-nightly_<version>-1_<debarch>.deb` が入ります。`publish-nightly` は全 Artifact を `dist/` にまとめて `dist/*` をリリースに添付するため、`.deb` もそのまま公開されます。Android は `--flavor nightly --split-per-abi --target-platform android-arm64,android-x64` のリリースビルドで、ビルドする ABI は `arm64-v8a` と `x86_64` です。既存のリリース鍵で署名・検証します。APK は `sardry-v<version>-<abi>.apk`、Windows は `sardry-v<version>-windows-x64.zip` です。
- `.deb` のインストール検証は PR ビルドの `verify-deb` で行います。

### リリースビルド（bump-release.yaml / build-release.yaml）

- 手動実行（`workflow_dispatch`）で `bump-release.yaml` に `MAJOR.MINOR.PATCH`（例: `1.0.0`、各数値は先頭 0 なし、`+N` は含めない）を指定すると、`main` の `pubspec.yaml` の `version: X.Y.Z+N` と既存の `v*` タグの最大 build 番号を読み、大きい方の build 番号に 1 を足した番号を使ってフルバージョン `X.Y.Z+<build>` を計算します。指定した `X.Y.Z` が現在より古ければ失敗しますが、同じ `X.Y.Z` は許可し build 番号だけ進めます。`main` 以外では実行できません。既存の `v<フルバージョン>` タグがある場合や、他の `release/*` ブランチの open な PR がある場合は失敗します。`release/v<フルバージョン>` ブランチが既に存在する場合は、同じ head の open PR が 1 件でブランチのバージョンが目的の値と一致するときだけ再利用し、それ以外は失敗します。
- `bump-release.yaml` は `release/v<フルバージョン>` ブランチを作成して `pubspec.yaml` の `version:` を更新コミットし、`main` 向けの PR を作成します。GitHub Actions の `GITHUB_TOKEN` が作成した PR では `pull_request` イベントが発火しないため、`gh workflow run build-pr.yaml --ref <branch>` で PR チェックを明示的に起動します。ブランチ保護の必須チェックを満たすかどうかはリポジトリの設定次第です。
- `bump-release.yaml` が `GITHUB_TOKEN` で PR を作成するには、リポジトリの **Settings > Actions > General** で **Allow GitHub Actions to create and approve pull requests** を有効にしておく必要があります。PR 作成に失敗した場合は作成したブランチを削除します。同じブランチの open な PR が既にある場合は、PR 作成をスキップして PR チェックの起動だけを再試行します。
- `build-release.yaml` は `main` 向けの PR がマージされたとき（merged かつ head ブランチが `release/v<フルバージョン>` と一致し、同一リポジトリの PR のみ）と、`main` に対する手動実行（`workflow_dispatch`、`main` の現在バージョンをリリースする用）で動きます。手動実行は `main` 以外では失敗します。マージ済み PR の `closed` イベントでは `GITHUB_REF` が `refs/heads/main` になるため、`github-pages` 環境の既定の main 限定ルールでもデプロイできます。
- `validate` で対象コミット（PR の場合はマージコミット、手動実行の場合は `main` のコミット）の `pubspec.yaml` のバージョン形式、タグ未存在、既存の `v*` タグの最大 build 番号より build 番号が大きいことを確認し、`analyze-test` の後に Linux（x64 / arm64、`debian:bookworm`、tar.gz と `.deb`）・Android（`prod` フレーバー、リリース鍵で署名）・Windows（zip）をビルドします。各ビルドジョブは対象コミットを checkout し、`pubspec.yaml` の書き換えは行いません（PR で bump 済みの値をそのまま使います）。
- `verify-deb` が PR ビルドと同様に Debian `bookworm` / `trixie` × `x64` / `arm64` で `.deb` をインストール検証します。
- Artifact 名は Linux が `sardry-release-linux-x64` と `sardry-release-linux-arm64`（`sardry-v<version>-linux-<arch>.tar.gz` と `sardry_<version>-1_<debarch>.deb`）、Android が `sardry-release-android`（`sardry-v<version>-<abi>.apk`）、Windows が `sardry-release-windows-x64`（`sardry-v<version>-windows-x64.zip`）です。
- すべて成功すると `publish-release` が成果物を `dist/` に集め、前回の `v*` タグからの変更（無ければ全コミット）を最大 50 件載せたリリースノートを作成し、タグがまだ無いことを再確認したうえで annotated tag `v<フルバージョン>` を作成・push し、`gh release create` で GitHub Release を作成します（プレリリースにはしません）。`gh release create` に失敗した場合は作成したタグを削除してロールバックします。
- `publish-release` の成功後、`publish-fdroid` が再利用可能ワークフロー `publish-fdroid.yaml` を呼び出し、現在のリリース版の arm64-v8a APK ともう一方のチャンネル（Nightly）の最新 arm64-v8a APK を同じ F-Droid リポジトリにまとめて GitHub Pages に公開します。Nightly がまだ無い場合はリリース版のみを公開します。
- ビルドや検証が失敗した場合、`publish-release` は実行されないため、タグや GitHub Release は作られません。リリース対象の実行だけが `concurrency`（`group: release`）で直列化され、通常の PR close は別グループになるため待機中のリリースをキャンセルしません。実行中のリリース処理もキャンセルされません。

### バージョンとビルド番号

- コミット数をビルド番号として使うのは Nightly だけです。
  - `build-name` は JST（Asia/Tokyo）の日付 `YYYY.MM.DD`（`TZ=Asia/Tokyo date +%Y.%m.%d`）
  - `build-number` は `git rev-list --count HEAD`
  - バージョン文字列は `YYYY.MM.DD+<コミット数>`
- `prepare` ジョブが履歴をすべて取得して（`fetch-depth: 0`）日付とコミット数を 1 回だけ計算し、各ビルドジョブと `publish-nightly` で共有します。
- PR ビルドはコミット数を数えず、`pubspec.yaml` のバージョンをそのまま使います。リリースビルドは `bump-release.yaml` が `pubspec.yaml` の `+N` を自動でインクリメントし、`build-release.yaml` はマージ済みの `pubspec.yaml` のバージョンをそのまま使います。コミット数を使うのは Nightly だけです。

### nightly リリースの差し替え

- 続けて push されたときは、新しい方で差し替えます。nightly を公開するジョブは `concurrency` で直列化し、新しい push があれば古い公開処理を取りやめます。
- 古いコミットのビルドが後から終わっても、`nightly` を古いもので上書きしません。公開済みの `nightly` タグがそのコミット以降を含んでいれば、そのビルドは公開しません。
- リリースには成果物と一緒に `nightly.json` を置きます。`nightly.json` には `version`（`YYYY.MM.DD+<コミット数>`）・`build`（コミット数）・`commit`・`title`（コミットの 1 行目）・`created_at` が入ります。アプリはこのファイルを読んで新しいビルドを知らせます。
- リリースノートには、前回の Nightly からの変更（マージコミットを除くコミットの 1 行目、最大 50 件）を載せます。

### ビルド情報の埋め込み

CI はビルド情報を `--dart-define` で埋め込みます。Nightly は `--build-name` / `--build-number` にも同じ値を渡します。

| 変数 | 内容 |
| --- | --- |
| `MV_BUILD_CHANNEL` | ビルドチャンネル（`nightly` / `debug` / `release`。未指定は開発ビルド） |
| `MV_APP_NAME` | 表示名（`Sardry` / `Sardry Nightly` / `Sardry Debug`） |
| `MV_BUILD_VERSION_NAME` | バージョン名（Nightly は `YYYY.MM.DD+<コミット数>`、リリースビルドは `pubspec.yaml` のバージョン（bump 済み）、PR ビルド／デバッグは `pubspec.yaml` の値） |
| `MV_BUILD_NUMBER` | ビルド番号（Nightly のみ。main のコミット数。リリースビルドは渡さない） |
| `MV_BUILD_SHA` | ビルドしたコミットの SHA |
| `MV_BUILD_REPO` | リポジトリ（`owner/name`） |

更新の確認は `MV_BUILD_CHANNEL=nightly` のビルドだけで行います。手元で `flutter build` / `flutter run` したものは「開発ビルド」になり、PR ビルドと同様に更新の確認はしません。フォークの CI でビルドしたものは、フォーク側のリポジトリの `nightly` を見ます。

## 関連ドキュメント

- [Android リリース署名の設定](android-release-signing.md)
