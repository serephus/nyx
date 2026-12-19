# Android mobile template (Rust + Bevy)

Rust + [Bevy] Android app scaffold with a Kotlin `GameActivity` shell and a
Gradle project under `android/`. The Nix flake provides the Rust toolchain with
the Android targets, `cargo-ndk`, JDK 21, Gradle 9, the Android SDK/NDK and all
the apps needed to build, sign, install and emulate the app.

The same `src/` also runs as a normal desktop window (`cargo run`), which is how
you iterate without touching the phone. The sample app is a minimal starter:
a glowing orb you can drag and a tappable button, drawn on a virtual 720×748
canvas and using one bundled font asset (`assets/fonts/demo.ttf`).

## Create a project

```console
nix flake new -t github:serephus/nyx#mobile myapp
cd myapp
direnv allow   # or: nix develop
cargo run      # desktop window
nix run .#build-release
```

## Toolchain

| Component | Version |
| --- | --- |
| Rust | stable (rust-overlay) with `aarch64`/`armv7`/`x86_64` Android targets |
| Bevy | 0.20.1 (`2d`, `audio`, `wav`, `android-game-activity`) |
| cargo-ndk | from nixpkgs |
| JDK | 21 |
| Gradle | 9.9.3 (nixpkgs `gradle_9`, no wrapper checked in) |
| Android Gradle Plugin | 9.5.3 |
| AndroidX GameActivity | 4.4.2 (must match the `android-activity` crate used by Bevy) |
| compileSdk / targetSdk | 37.1 / 37 |
| build-tools | 37.0.0 |
| NDK | 28.2.13676358 (r28c) |
| minSdk | 26 (minimum for `bevy_audio`) |
| Emulator image | Android 15 (API 35), `google_apis`, `x86_64` |

Keep `androidSdkVersion`, `buildToolsVersion`, `ndkVersion` in `flake.nix` in
sync with `android/app/build.gradle.kts` and `android/gradle/libs.versions.toml` when
bumping any of these.

## Common commands

Inside `nix develop`:

```console
cargo run                          # desktop window (480×500, same virtual canvas)
cargo test                         # unit tests, no device needed
cargo fmt --check
cargo clippy --all-targets -- --deny warnings

# By hand: cross-compile the cdylib and let Gradle assemble the APK
cargo ndk -t arm64-v8a -P 26 -o android/app/src/main/jniLibs build --release
(cd android && gradle --no-daemon :app:assembleRelease)
```

Or through the flake apps (they work from any subdirectory):

```console
nix run .#build-debug          # arm64-v8a debug APK -> ./template-debug.apk
nix run .#build-release        # arm64-v8a release APK -> ./template-release.apk
nix run .#install-debug        # build, install on the connected phone, launch
nix run .#install-release      # build, re-sign with your key, install, launch
nix run .#run                  # debug build from this checkout + install + launch
nix run .#test                 # desktop cargo test
nix run .#lint                 # cargo fmt --check + cargo clippy
nix run .#sign -- app.apk      # (re-)sign an APK/AAB (local keystore or --pkcs11)
nix run .#emulator-debug       # boot x86_64 emulator, install debug APK, launch
nix run .#emulator-release     # boot x86_64 emulator, install release APK, launch
```

Short aliases: `build`, `install`, `apk`, `apk-release`, `release` map to the
release variants; `apk-debug` maps to `build-debug`; `emulator` maps to
`emulator-release`; the default app is `build-release`.

The Gradle release APK is signed with the debug key so `assembleRelease` works
out of the box. `install-release` and `nix run .#sign` re-sign it with your
persistent key (`~/.android/template-release.keystore`, created on first use) or
a PKCS#11/YubiKey token (`--pkcs11`; see `nix run .#sign -- --help`).

`emulator-*` apps are only exposed on `x86_64-linux`. The first emulator start
downloads/boots an AVD `template_api35` under `./.android/avd` (several GB); the
AVD's virtual screen is 720×1280 so software rendering stays responsive. On a
headless host, SwiftShader's Vulkan driver can be unstable with Bevy/wgpu (the
emulator may exit while wgpu initialises); use a real GPU (`-gpu auto`) or a
physical device when possible.

| Variable | Used by | Meaning |
| --- | --- | --- |
| `ANDROID_SERIAL` | install, emulator, run | Pick a device when several are attached |
| `CARGO_BUILD_JOBS` | all builds | Cargo/rustc parallelism (default `2`) |
| `APP_EMULATOR_FLAGS` | emulator | Extra flags for `emulator` (default `-gpu auto`; use `-no-window -gpu swiftshader_indirect` for headless) |
| `APP_AVD` | emulator | AVD name (default `template_api35`) |
| `APP_KEYSTORE` / `APP_KEYSTORE_PASSWORD` | sign, install-release | Keystore (default `~/.android/template-release.keystore`, password `template`) |
| `APP_PKCS11_PIN` / `APP_PKCS11_LIB` | sign, install-release | PKCS#11 token PIN/module defaults |
| `ANDROID_AVD_HOME` | emulator | Where AVDs live (default `./.android/avd`) |

## Project layout

```text
flake.nix              dev shell, apps (build/install/run/sign/test/lint/emulator)
Cargo.toml / Cargo.lock
src/lib.rs             Bevy app: setup, touch/mouse input, virtual canvas, demo scene
src/main.rs            desktop entry point (`cargo run`)
assets/fonts/demo.ttf  bundled font loaded through Bevy's AssetServer
android/               Gradle + Kotlin GameActivity shell (no wrapper)
  app/build.gradle.kts     namespace/appId, SDK levels, ABI filters, assets dir
  app/src/main/kotlin/dev/serephus/template/MainActivity.kt
  app/src/main/AndroidManifest.xml
  gradle/libs.versions.toml
.github/               CI workflow + dependabot/anastome config
```

## How it works

- **Rust side**: `#[bevy_main]` on `pub fn main` generates `android_main` for
  Android; the desktop binary calls the same function. On Android the window is
  borderless fullscreen with `WinitSettings::mobile()`; on desktop it is a
  480×500 window with scale factor 1.
- **Virtual canvas**: the orthographic camera uses `ScalingMode::AutoMin` for
  720×748 virtual units. `to_virtual` / `to_world` in `src/lib.rs` convert
  between window pixels and virtual coordinates so input and layout work on any
  screen size (including the Galaxy Z Flip cover screen).
- **Assets**: project-root `assets/` is added as a Gradle assets source dir, so
  Bevy's `AssetServer` finds `fonts/demo.ttf` on Android; on desktop it reads
  the same `./assets` directory.
- **Build**: the flake's build apps run `cargo ndk … -o android/app/src/main/jniLibs`
  to cross-compile `libtemplate.so`, then invoke Gradle's `assembleDebug` /
  `assembleRelease` to wrap it with the Kotlin `GameActivity` shell. Every
  build removes and repopulates `jniLibs/` so the packaged ABI always matches
  the target (`arm64-v8a` for phone apps, `x86_64` for emulator apps).
- **Emulator**: the emulator apps build the x86_64 APK with the same flow, boot
  a headless-capable AVD (API 35), wait for boot, install the APK and launch
  `dev.serephus.template/.MainActivity`.

## Renaming the template

Replace these identifiers consistently:

- Crate/library/bin name `template` in `Cargo.toml` (`[package]`, `[lib]`,
  `[[bin]]`) and `src/main.rs`.
- Application id / namespace `dev.serephus.template` and label `Template` in
  `android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`
  (`android.app.lib_name` is `template`), `android/settings.gradle.kts`
  (`rootProject.name`), and `flake.nix` (`appId`).
- Kotlin package + directory `android/app/src/main/kotlin/dev/serephus/template/`
  and `MainActivity.kt` (`System.loadLibrary("template")`).
- `assets/fonts/demo.ttf` and `src/lib.rs` are demo content; replace them with
  your own game.

## Notes

- Android only. Bevy supports iOS too, but building/signing an iOS app needs
  macOS + Xcode; see Bevy's `examples/mobile` for the upstream Xcode project if
  you want to add that later.
- The flake exposes apps (like the `android` template), not hermetic Nix
  `packages.apk*` derivations: Gradle/Maven dependencies are downloaded on the
  first build and cached in `~/.gradle`.
- `game-activity` requires matching versions between the AndroidX artifact
  (`gamesActivity` in `libs.versions.toml`) and Bevy's `android-activity` crate;
  bump them together.

[Bevy]: https://bevy.org
