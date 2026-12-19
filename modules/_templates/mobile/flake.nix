{
  description = "Android template with Rust, Bevy and Gradle";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixit = {
      url = "github:serephus/nixit";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-utils.follows = "flake-utils";
      inputs.rust-overlay.follows = "rust-overlay";
    };
  };

  outputs =
    {
      nixpkgs,
      flake-utils,
      rust-overlay,
      nixit,
      ...
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    {
      githubRepositories.template = nixit.lib.githubRepository {
        owner = "serephus";
        name = "template";

        description = "Android app template: Rust, Bevy and Gradle";
        homepage = "homepage";
        topics = [
          "android"
          "rust"
          "bevy"
          "gradle"
          "nix"
        ];
        visibility = "public";

        features = {
          wiki.enable = false;
          issues.enable = true;
          projects.enable = false;
          discussions.enable = false;
        };

        is_template = false;
        is_archived = false;

        pull = {
          merge.enable = true;
          squash.enable = false;
          rebase.enable = false;
          auto_merge = true;
          delete_branch_on_merge = true;
          update_branch = true;
        };

        actions = {
          enable = true;
          policy = "all";
          default_token_permissions = "read";
          allow_pr_approval = false;
        };

        rulesets = {
          default = {
            enforcement = "active";
            conditions.ref_name.include = [ "~DEFAULT_BRANCH" ];
            rules = [
              { type = "deletion"; }
              { type = "non_fast_forward"; }
            ];
          };
          pr = {
            enforcement = "active";
            conditions.ref_name.include = [ "~DEFAULT_BRANCH" ];
            rules = [
              {
                type = "required_status_checks";
                parameters = {
                  do_not_enforce_on_create = true;
                  strict_required_status_checks_policy = true;
                  required_status_checks = [
                    {
                      context = "anastome";
                      integration_id = 6070591;
                    }
                  ];
                };
              }
            ];
          };
        };
      };
    }
    // flake-utils.lib.eachSystem systems (
      system:
      let
        pkgs = import nixpkgs {
          inherit system;
          overlays = [ rust-overlay.overlays.default ];
          config = {
            allowUnfree = true;
            android_sdk.accept_license = true;
          };
        };

        inherit (pkgs) lib;

        # Rust toolchain with the Android targets (cargo-ndk cross-compiles the
        # cdylib) plus the usual tools for the desktop build.
        rust = pkgs.rust-bin.stable.latest.default.override {
          targets = [
            "aarch64-linux-android" # phones (64 bit)
            "armv7-linux-androideabi" # optional 32 bit phones
            "x86_64-linux-android" # emulator
          ];
          extensions = [
            "clippy"
            "rust-analyzer"
            "rustfmt"
          ];
        };

        # Keep these in sync with android/app/build.gradle.kts and
        # android/gradle/libs.versions.toml.
        androidSdkVersion = "37.1";
        buildToolsVersion = "37.0.0";
        ndkVersion = "28.2.13676358";
        # The emulator system image only exists for released platform levels; the
        # app has minSdk 26 and runs fine on Android 15 (API 35).
        emulatorSdkVersion = "35";

        jdk = pkgs.jdk21;
        gradle = pkgs.gradle_9;
        cargoNdk = pkgs.cargo-ndk;
        hostCc = pkgs.stdenv.cc;

        androidComposition =
          extra:
          pkgs.androidenv.composeAndroidPackages (
            {
              platformVersions = [ androidSdkVersion ];
              buildToolsVersions = [ buildToolsVersion ];
              includeNDK = true;
              inherit ndkVersion;
              includeCmake = false;
              includeSources = false;
              includeEmulator = false;
              includeSystemImages = false;
            }
            // extra
          );

        sdk = androidComposition { };

        # Used only by the emulator apps: a released system image (API 35) for
        # the x86_64 emulator, separate so it is not pulled into the dev shell.
        emulatorSdk = pkgs.androidenv.composeAndroidPackages {
          platformVersions = [ emulatorSdkVersion ];
          buildToolsVersions = [ buildToolsVersion ];
          includeNDK = false;
          includeCmake = false;
          includeSources = false;
          includeEmulator = true;
          includeSystemImages = true;
          systemImageTypes = [ "google_apis" ];
          abiVersions = [ "x86_64" ];
        };

        androidHome = composition: "${composition.androidsdk}/libexec/android-sdk";
        ndkHome = composition: "${androidHome composition}/ndk/${ndkVersion}";
        buildTools = composition: "${androidHome composition}/build-tools/${buildToolsVersion}";

        appId = "dev.serephus.template";
        activity = "${appId}/.MainActivity";
        debugApk = "android/app/build/outputs/apk/debug/app-debug.apk";
        releaseApk = "android/app/build/outputs/apk/release/app-release.apk";

        # Walk up to the project root (Cargo.toml + android/), then point Rust,
        # cargo-ndk and Gradle at the flake's toolchains.
        projectPreamble = ''
          dir="$PWD"
          while [ "$dir" != "/" ] && { [ ! -f "$dir/Cargo.toml" ] || [ ! -f "$dir/android/settings.gradle.kts" ]; }; do
            dir="$(dirname "$dir")"
          done
          if [ "$dir" = "/" ]; then
            echo "error: no template project found above $PWD" >&2
            exit 1
          fi
          cd "$dir"

          export JAVA_HOME="${jdk.home}"
          export ANDROID_HOME="${androidHome sdk}"
          export ANDROID_SDK_ROOT="$ANDROID_HOME"
          export ANDROID_NDK_HOME="${ndkHome sdk}"
          export ANDROID_NDK_ROOT="$ANDROID_NDK_HOME"
          # NixOS cannot run the generic-Linux aapt2 that AGP downloads from
          # Maven, so point AGP at the SDK's patched copy instead.
          export GRADLE_OPTS="-Dorg.gradle.project.android.aapt2FromMavenOverride=${buildTools sdk}/aapt2"
          export PATH="$ANDROID_HOME/platform-tools:${buildTools sdk}:$PATH"
        '';

        # Shared by every app that builds the APK. `abi` is the cargo-ndk ABI
        # name: arm64-v8a for phones, x86_64 for the emulator.
        buildApk =
          { release, abi }:
          let
            profile = if release then "Release" else "Debug";
            cargoArgs = if release then "--release" else "";
          in
          ''
            export CARGO_BUILD_JOBS=''${CARGO_BUILD_JOBS:-2}

            echo "building libtemplate.so (${abi}, release=${lib.boolToString release})"
            rm -rf android/app/src/main/jniLibs
            mkdir -p android/app/src/main/jniLibs
            ndk_platform=(-P 26)
            if cargo ndk --help 2>&1 | grep -q -- "-p, --platform"; then
              ndk_platform=(-p 26)
            fi
            cargo ndk -t ${abi} "''${ndk_platform[@]}" -o android/app/src/main/jniLibs build --locked --jobs "''${CARGO_BUILD_JOBS:-2}" ${cargoArgs}

            echo "assembling ${if release then "release" else "debug"} APK"
            (
              cd android
              ${gradle}/bin/gradle --no-daemon --console=plain :app:assemble${profile}
            )
          '';

        buildRuntimeInputs = [
          rust
          hostCc
          cargoNdk
          jdk
          gradle
          sdk.androidsdk
          pkgs.coreutils
          pkgs.gnugrep
        ];

        signScript = pkgs.writeShellScriptBin "template-sign" ''
          set -euo pipefail

          export PATH=${
            lib.makeBinPath [
              sdk.androidsdk
              jdk
              pkgs.opensc
              pkgs.zip
            ]
          }:${sdk.androidsdk}/libexec/android-sdk/build-tools/${buildToolsVersion}:$PATH

          opensc_pkcs11=${pkgs.opensc}/lib/opensc-pkcs11.so
          ykcs11=${pkgs.yubico-piv-tool}/lib/libykcs11.so

          usage() {
            cat <<'EOF'
          usage: template-sign [options] [APK|AAB]      (default: ./template-release.apk)

          Signs (or re-signs) an APK or an AAB in place. The kind is inferred
          from the file name: *.aab is signed with jarsigner, anything else
          with apksigner.

          Keystore (default)
            APP_KEYSTORE           default: ~/.android/template-release.keystore
            APP_KEYSTORE_PASSWORD  default: template
          (the keystore is created on first use)

          PKCS#11 token (YubiKey, Nitrokey, HSM): keep the key on the device
            --pkcs11              sign with a token
            --list                show the token, its keys and certificates
            --alias NAME          key to use (default: auto-detected)
            --slot N              slotListIndex, default 0
            --lib PATH            PKCS#11 module: Yubico's libykcs11 by default,
                                  OpenSC as a fallback
          The PIN is asked for interactively (or read from stdin when piped).
          APP_PKCS11_PIN can still be set for scripts, APP_PKCS11_LIB/SLOT/ALIAS
          work as defaults for the options above.
          EOF
          }

          token_hints() {
            cat >&2 <<'EOF'

          Things that usually go wrong:
            * no token: is the YubiKey plugged in? On NixOS enable pcscd
              (services.pcscd.enable = true) and check with `pcsc_scan`.
            * wrong PIN: three failures block the PIN. Unblock with the PUK:
              `ykman piv access unblock-pin`, then `ykman piv access change-pin`.
            * no certificate on the token: create one in the signing slot 9c:
              ykman piv keys generate --pin-policy once --algorithm RSA2048 \\
                9c pubkey.pem
              ykman piv certificates generate --subject "CN=... upload" 9c pubkey.pem
            * a P-384/P-521 key cannot sign APKs; Android accepts RSA
              2048/3072/4096 and EC P-256. Play accepts the same for AABs.
            * touch policy "always": touch the key once per signature scheme.
            * PIN policy "always" (CKA_ALWAYS_AUTHENTICATE): Java's PKCS#11
              provider cannot re-enter the PIN for every signature, so it fails
              with CKR_USER_NOT_LOGGED_IN. Check with `ykman piv keys info 9c`
              and regenerate the signing key with --pin-policy once.
            `template-sign --list` shows what the token actually holds.
          EOF
          }

          # Show the token, its certificates and their key algorithms.
          list_token() {
            local module=$1 info
            if ! info=$(pkcs11-tool --module "$module" --list-slots 2>&1); then
              echo "$info" >&2
              token_hints
              return 1
            fi
            echo "$info"
            echo
            echo "Certificates:"
            pkcs11-tool --module "$module" --list-objects --type cert 2>/dev/null |
              sed -n 's/^  label: */  - /p'
            echo "Keys:"
            pkcs11-tool --module "$module" --list-objects --type pubkey 2>/dev/null |
              grep -E "^Public Key Object|^  label:" | sed 's/^/  /'
          }

          # Choose the certificate to sign with: --alias wins, then the PIV
          # digital-signature slot, then a sole certificate, then ask.
          pick_alias() {
            local module=$1 cert choice
            if [[ -n $alias ]]; then
              printf '%s' "$alias"
              return 0
            fi
            mapfile -t certs < <(
              pkcs11-tool --module "$module" --list-objects --type cert 2>/dev/null |
                sed -n 's/^  label: *//p'
            )
            ((''${#certs[@]})) || return 1
            for cert in "''${certs[@]}"; do
              case "$cert" in
                *"Digital Signature"*)
                  printf '%s' "$cert"
                  return 0
                  ;;
              esac
            done
            if ((''${#certs[@]} == 1)); then
              printf '%s' "''${certs[0]}"
              return 0
            fi
            echo "several keys on the token:" >&2
            local i
            for i in "''${!certs[@]}"; do
              echo "  $((i + 1))) ''${certs[i]}" >&2
            done
            read -r -p "Which one? " choice
            printf '%s' "''${certs[choice - 1]:?invalid choice}"
          }

          # Read the PIN without echoing it, printing one '*' per keystroke.
          read_pin() {
            local pin="" char=""
            if [[ -n ''${APP_PKCS11_PIN:-} ]]; then
              printf '%s' "$APP_PKCS11_PIN"
              return 0
            fi
            if [[ ! -t 0 ]]; then
              # Piped, e.g. `pass show yubikey | template-sign --pkcs11 app.apk`
              IFS= read -r pin || true
              printf '%s' "$pin"
              return 0
            fi
            printf 'YubiKey PIN: ' >&2
            while IFS= read -r -s -n1 char; do
              case "$char" in
                "")
                  break # Enter
                  ;;
                $'\x7f' | $'\b') # Backspace
                  if [[ -n $pin ]]; then
                    pin=''${pin%?}
                    printf '\b \b' >&2
                  fi
                  ;;
                *)
                  pin+=$char
                  printf '*' >&2
                  ;;
              esac
            done
            printf '\n' >&2
            printf '%s' "$pin"
          }

          artifact=""
          alias=""
          slot=''${APP_PKCS11_SLOT:-0}
          module=''${APP_PKCS11_LIB:-}
          use_token=0
          list_only=0

          while (($#)); do
            case "$1" in
              --pkcs11) use_token=1 ;;
              --list) list_only=1; use_token=1 ;;
              --alias) use_token=1; alias=''${2:?--alias needs a value}; shift ;;
              --slot) use_token=1; slot=''${2:?--slot needs a value}; shift ;;
              --lib) use_token=1; module=''${2:?--lib needs a value}; shift ;;
              -h | --help) usage; exit 0 ;;
              -*) echo "unknown option: $1" >&2; usage >&2; exit 2 ;;
              *) artifact=$1 ;;
            esac
            shift
          done

          # Older behaviour: the environment selects the token as well.
          if [[ -n ''${APP_PKCS11_LIB:-} || -n ''${APP_PKCS11_PIN:-} ]]; then
            use_token=1
          fi
          [[ -n ''${APP_PKCS11_ALIAS:-} ]] && alias=$APP_PKCS11_ALIAS
          requested_alias=$alias

          if ((list_only)); then
            # Show the first module that actually sees a token.
            for candidate in "''${module:-$ykcs11}" "$ykcs11" "$opensc_pkcs11"; do
              [[ -f $candidate ]] || continue
              if pkcs11-tool --module "$candidate" --list-slots 2>/dev/null |
                grep -q "token label"; then
                list_token "$candidate"
                exit $?
              fi
            done
            echo "no PKCS#11 token found (is the YubiKey plugged in?)" >&2
            token_hints
            exit 1
          fi

          artifact=''${artifact:-./template-release.apk}
          [[ -f $artifact ]] || { echo "no such file: $artifact" >&2; exit 1; }

          # Play takes AABs (JARs), devices take APKs. The extension decides
          # which signer and which verifier are used.
          is_bundle=0
          case "$artifact" in
            *.aab) is_bundle=1 ;;
          esac

          # jarsigner adds a signature instead of replacing one, so any
          # signature already in the bundle has to go first; otherwise the
          # result fails verification. zip exits 12 when there is nothing to
          # remove (an unsigned bundle).
          if ((is_bundle)); then
            status=0
            zip -q -d "$artifact" \
              'META-INF/*.SF' 'META-INF/*.RSA' 'META-INF/*.DSA' 'META-INF/*.EC' \
              2>/dev/null || status=$?
            if ((status != 0 && status != 12)); then
              echo "could not remove the old signature from $artifact (zip: $status)" >&2
              exit 1
            fi
          fi

          if ((use_token)); then
            # Yubico's own module is the one that keeps the PIV login alive
            # between the KeyStore lookup and the signature; OpenSC is used as a
            # fallback (and is what other tokens need). --lib picks only one.
            if [[ -n $module ]]; then
              modules=("$module")
            else
              modules=("$ykcs11" "$opensc_pkcs11")
            fi

            pin=""
            signed=0
            for module in "''${modules[@]}"; do
              [[ -f $module ]] || {
                echo "PKCS#11 module not found: $module" >&2
                continue
              }
              if ! info=$(pkcs11-tool --module "$module" --list-slots 2>&1) ||
                ! grep -q "token label" <<<"$info"; then
                echo "no token via ''${module##*/}" >&2
                continue
              fi

              label=$(sed -n 's/.*token label *: *//p' <<<"$info" | head -1)
              serial=$(sed -n 's/.*serial num *: *//p' <<<"$info" | head -1)
              echo "token: $label ($serial) via ''${module##*/}"

              alias=$requested_alias
              if ! alias=$(pick_alias "$module"); then
                echo "no certificate on the token" >&2
                token_hints
                exit 1
              fi
              echo "key:   $alias"

              config=$(mktemp)
              trap 'rm -f "$config"; unset APP_PKCS11_PIN' EXIT
              {
                echo "name=template-token"
                echo "library=$module"
                echo "slotListIndex=$slot"
              } >"$config"

              # apksigner and jarsigner instantiate SunPKCS11 through
              # reflection, and the JDK does not export that package: apksigner
              # runs in the unnamed module, the jar tool in jdk.jartool. Only the
              # launcher's JDK_JAVA_OPTIONS accepts module options (not
              # JAVA_TOOL_OPTIONS).
              export JDK_JAVA_OPTIONS="''${JDK_JAVA_OPTIONS:-} --add-exports jdk.crypto.cryptoki/sun.security.pkcs11=ALL-UNNAMED --add-exports jdk.crypto.cryptoki/sun.security.pkcs11=jdk.jartool"

              if [[ -z ''${pin:-} ]]; then
                pin=$(read_pin)
                if [[ -z ''${pin:-} ]]; then
                  echo "empty PIN" >&2
                  exit 1
                fi
                # The PIN goes through the environment of this one command, not
                # argv, and stays around for a retry with the other module.
                export APP_PKCS11_PIN=$pin
                unset pin
              fi

              echo "signing $artifact (touch the key if it blinks)"
              # `--provider-class`/`-providerClass` installs SunPKCS11 in the
              # JCA: without it the KeyStore hands out a key that no provider
              # can sign with ("No installed provider supports this key").
              ok=0
              if ((is_bundle)); then
                # An AAB is a JAR: jarsigner writes the v1 JAR signature Play
                # expects. It infers SHA-256 and RSA/ECDSA from the key.
                if output=$(jarsigner \
                  -keystore NONE \
                  -storetype PKCS11 \
                  -providerClass sun.security.pkcs11.SunPKCS11 \
                  -providerArg "$config" \
                  -storepass:env APP_PKCS11_PIN \
                  "$artifact" "$alias" 2>&1); then
                  ok=1
                fi
              else
                if output=$(apksigner sign \
                  --ks NONE \
                  --ks-type PKCS11 \
                  --provider-class sun.security.pkcs11.SunPKCS11 \
                  --provider-arg "$config" \
                  --ks-key-alias "$alias" \
                  --ks-pass env:APP_PKCS11_PIN \
                  --key-pass env:APP_PKCS11_PIN \
                  "$artifact" 2>&1); then
                  ok=1
                fi
              fi
              if ((ok)); then
                grep -v '^NOTE: Picked up JDK_JAVA_OPTIONS' <<<"$output" >&2 || true
                signed=1
                break
              fi

              grep -v '^NOTE: Picked up JDK_JAVA_OPTIONS' <<<"$output" >&2 || true
              # Never retry a rejected PIN: three failures block the card.
              if grep -qE 'FailedLoginException|CKR_PIN_INCORRECT|CKR_PIN_LOCKED' <<<"$output"; then
                token_hints
                exit 1
              fi
              if grep -q 'CKR_USER_NOT_LOGGED_IN' <<<"$output"; then
                cat >&2 <<'EOF'
          the token logged out between loading the key and signing it. Java's
          PKCS#11 provider cannot re-enter the PIN for every signature, which a
          key with PIN policy "always" demands (CKA_ALWAYS_AUTHENTICATE).
          `ykman piv keys info 9c` shows it; if it says "PIN required for use:
          ALWAYS", regenerate the signing key with --pin-policy once.
          EOF
              fi
              echo "''${module##*/} could not sign with this token; trying the next PKCS#11 module" >&2
            done

            if ((signed == 0)); then
              echo "could not sign with any PKCS#11 module" >&2
              token_hints
              exit 1
            fi
          else
            keystore=''${APP_KEYSTORE:-$HOME/.android/template-release.keystore}
            password=''${APP_KEYSTORE_PASSWORD:-template}

            if [[ ! -f $keystore ]]; then
              echo "creating keystore $keystore"
              mkdir -p "$(dirname "$keystore")"
              keytool -genkeypair -noprompt \
                -keystore "$keystore" \
                -storepass "$password" -keypass "$password" \
                -alias template -keyalg RSA -keysize 2048 -validity 10000 \
                -dname "CN=Template, O=Template, C=US"
            fi

            # jarsigner needs the key alias, while apksigner just takes the
            # only key in the keystore.
            export APP_KEYSTORE_PASSWORD=$password

            if ((is_bundle)); then
              alias=$(LC_ALL=C keytool -list -v -keystore "$keystore" \
                -storepass:env APP_KEYSTORE_PASSWORD 2>/dev/null |
                sed -n 's/^Alias name: //p' | head -1 || true)
              if [[ -z $alias ]]; then
                echo "no private key entry in $keystore" >&2
                exit 1
              fi
              jarsigner \
                -keystore "$keystore" \
                -storetype PKCS12 \
                -storepass:env APP_KEYSTORE_PASSWORD \
                "$artifact" "$alias"
            else
              apksigner sign \
                --ks "$keystore" \
                --ks-pass "pass:$password" \
                --key-pass "pass:$password" \
                "$artifact"
            fi
          fi

          # sed reads all of its input (head would close the pipe and, with
          # pipefail, make a successful signing look like a failure).
          if ((is_bundle)); then
            jarsigner -verify -certs "$artifact" | sed -n '1,4p'
          else
            apksigner verify --print-certs "$artifact" | sed -n '1,3p'
          fi
        '';

        mkBuildApp =
          { release }:
          let
            profileLower = if release then "release" else "debug";
          in
          {
            type = "app";
            program = "${
              pkgs.writeShellApplication {
                name = "template-build-${profileLower}";
                runtimeInputs = buildRuntimeInputs;
                text = ''
                  set -euo pipefail
                  ${projectPreamble}
                  ${buildApk {
                    inherit release;
                    abi = "arm64-v8a";
                  }}

                  out=''${1:-./template-${profileLower}.apk}
                  cp -f ${if release then releaseApk else debugApk} "$out"
                  chmod u+w "$out"
                  echo "wrote $out ($(du -h "$out" | cut -f1))"
                  ${lib.optionalString release ''
                    echo "it is signed with the default debug key;"
                    echo "run 'nix run .#sign -- $out' to sign it with yours"
                  ''}
                '';
              }
            }/bin/template-build-${profileLower}";
            meta.description =
              if release then
                "Build the release APK (arm64-v8a) and copy it to ./template-release.apk"
              else
                "Build the debug APK (arm64-v8a) and copy it to ./template-debug.apk";
          };

        mkInstallApp =
          { release }:
          let
            profileLower = if release then "release" else "debug";
            apkRel = if release then releaseApk else debugApk;
          in
          {
            type = "app";
            program = "${
              pkgs.writeShellApplication {
                name = "template-install-${profileLower}";
                runtimeInputs = buildRuntimeInputs;
                text = ''
                  set -euo pipefail
                  ${projectPreamble}
                  ${buildApk {
                    inherit release;
                    abi = "arm64-v8a";
                  }}

                  tmp=$(mktemp --suffix=.apk)
                  trap 'rm -f "$tmp"' EXIT
                  cp -f ${apkRel} "$tmp"
                  chmod u+w "$tmp"
                  ${lib.optionalString release ''
                    # The Gradle APK is signed with the debug key, so re-sign it
                    # with your key: a YubiKey (`--pkcs11`), or the local keystore
                    # by default.
                    ${signScript}/bin/template-sign "$tmp"
                  ''}

                  devices=$(adb devices | awk 'NR > 1 && $2 == "device"' | wc -l)
                  if [[ -z ''${ANDROID_SERIAL:-} && $devices -gt 1 ]]; then
                    echo "more than one device is connected; pick one with ANDROID_SERIAL=<serial>" >&2
                    adb devices >&2
                    exit 1
                  fi
                  if ((devices == 0)); then
                    echo "no device connected; plug in a phone and enable USB debugging" >&2
                    adb devices >&2
                    exit 1
                  fi

                  adb install -r "$tmp"
                  adb shell am start -n ${activity}
                  echo "template installed and launched"
                '';
              }
            }/bin/template-install-${profileLower}";
            meta.description =
              if release then
                "Build the release APK, sign it (YubiKey with --pkcs11), install it on the connected phone and launch it"
              else
                "Build the debug APK, install it on the connected phone and launch it";
          };

        runApp = {
          type = "app";
          program = "${
            pkgs.writeShellApplication {
              name = "template-run";
              runtimeInputs = buildRuntimeInputs;
              text = ''
                set -euo pipefail
                ${projectPreamble}
                ${buildApk {
                  release = false;
                  abi = "arm64-v8a";
                }}

                devices=$(adb devices | awk 'NR > 1 && $2 == "device"' | wc -l)
                if ((devices == 0)); then
                  echo "no device connected; plug in a phone and enable USB debugging" >&2
                  adb devices >&2
                  exit 1
                fi
                adb install -r ${debugApk}
                adb shell am start -n ${activity}
                echo "template debug build installed and launched"
              '';
            }
          }/bin/template-run";
          meta.description = "Debug build from this checkout, installed and started on the connected phone";
        };

        # Desktop host libraries for `cargo run` / `cargo test` (Bevy with the
        # `2d` + `audio` features links ALSA, X11/Wayland and loads Vulkan).
        linuxDeps = with pkgs; [
          alsa-lib
          udev
          libGL
          vulkan-loader
          libX11
          libXcursor
          libXi
          libXrandr
          libxkbcommon
          wayland
        ];

        mkCargoApp =
          {
            name,
            description,
            script,
          }:
          {
            type = "app";
            program = "${
              pkgs.writeShellApplication {
                inherit name;
                runtimeInputs = [
                  rust
                  hostCc
                  pkgs.pkg-config
                ]
                ++ linuxDeps;
                text = ''
                  set -euo pipefail
                  export PKG_CONFIG_PATH=${lib.makeSearchPath "lib/pkgconfig" (map lib.getDev linuxDeps)}
                  export LD_LIBRARY_PATH=${lib.makeLibraryPath linuxDeps}
                  export CARGO_BUILD_JOBS=''${CARGO_BUILD_JOBS:-2}

                  dir="$PWD"
                  while [ "$dir" != "/" ] && [ ! -f "$dir/Cargo.toml" ]; do
                    dir="$(dirname "$dir")"
                  done
                  if [ "$dir" = "/" ]; then
                    echo "error: no Cargo.toml found above $PWD" >&2
                    exit 1
                  fi
                  cd "$dir"

                  ${script}
                '';
              }
            }/bin/${name}";
            meta.description = description;
          };

        testApp = mkCargoApp {
          name = "template-test";
          description = "Run the desktop unit tests (cargo test)";
          script = ''
            cargo test --locked --jobs "''${CARGO_BUILD_JOBS:-2}" "$@"
          '';
        };

        lintApp = mkCargoApp {
          name = "template-lint";
          description = "Check formatting and lints (cargo fmt --check, cargo clippy)";
          script = ''
            cargo fmt --check
            cargo clippy --locked --all-targets --jobs "''${CARGO_BUILD_JOBS:-2}" -- --deny warnings
          '';
        };

        mkEmulatorApp =
          { release }:
          let
            profileLower = if release then "release" else "debug";
            apkRel = if release then releaseApk else debugApk;
          in
          {
            type = "app";
            program = "${
              pkgs.writeShellApplication {
                name = "template-emulator-${profileLower}";
                runtimeInputs = buildRuntimeInputs ++ [
                  emulatorSdk.androidsdk
                  pkgs.gnused
                ];
                text = ''
                  set -euo pipefail
                  ${projectPreamble}
                  ${buildApk {
                    inherit release;
                    abi = "x86_64";
                  }}

                  # Prefer the emulator SDK's tools (avdmanager/adb/emulator) over the
                  # main SDK's, which has no system images.
                  export PATH="${
                    lib.makeBinPath [
                      emulatorSdk.androidsdk
                      jdk
                    ]
                  }:$PATH"
                  export ANDROID_HOME="${androidHome emulatorSdk}"
                  export ANDROID_SDK_ROOT="$ANDROID_HOME"
                  export ANDROID_USER_HOME=''${ANDROID_USER_HOME:-$HOME/.android}

                  # A virtual device needs several GB; keep it next to the project so
                  # it does not fill up a small home directory.
                  if [[ -z ''${ANDROID_AVD_HOME:-} ]]; then
                    ANDROID_AVD_HOME=$PWD/.android/avd
                  fi
                  export ANDROID_AVD_HOME
                  mkdir -p "$ANDROID_AVD_HOME"
                  export TMPDIR=$PWD/.android/tmp
                  mkdir -p "$TMPDIR"

                  avd=''${APP_AVD:-template_api${emulatorSdkVersion}}
                  image="system-images;android-${emulatorSdkVersion};google_apis;x86_64"

                  if [[ -z ''${ANDROID_SERIAL:-} ]]; then
                    if ! avdmanager list avd -c 2>/dev/null | grep -qx "$avd"; then
                      echo "creating AVD '$avd' ($image) in $ANDROID_AVD_HOME"
                      echo no | avdmanager create avd --force -n "$avd" -k "$image" -d pixel_6 >/dev/null
                    fi

                    # A small virtual screen keeps software rendering responsive.
                    config=$ANDROID_AVD_HOME/$avd.avd/config.ini
                    if [[ -f $config ]]; then
                      sed -i -E \
                        -e 's/^disk\.dataPartition\.size *=.*/disk.dataPartition.size = 2G/' \
                        -e 's/^hw\.lcd\.width *=.*/hw.lcd.width = 720/' \
                        -e 's/^hw\.lcd\.height *=.*/hw.lcd.height = 1280/' \
                        -e 's/^hw\.lcd\.density *=.*/hw.lcd.density = 320/' \
                        "$config"
                    fi

                    echo "booting the emulator (the first start takes a minute)"
                    # shellcheck disable=SC2086
                    "$ANDROID_HOME/emulator/emulator" -avd "$avd" \
                      -no-snapshot -no-boot-anim \
                      ''${APP_EMULATOR_FLAGS:--gpu auto} &
                    emulator_pid=$!
                    trap 'kill $emulator_pid 2>/dev/null || true' EXIT

                    # `adb wait-for-device` refuses to run when a phone is attached as
                    # well, so poll for the emulator instead.
                    serial=""
                    for _ in $(seq 180); do
                      serial=$(adb devices | awk '$1 ~ /^emulator-/ && $2 == "device" { print $1; exit }')
                      [[ -n $serial ]] && break
                      sleep 1
                    done
                    [[ -n $serial ]] || { echo "the emulator did not start" >&2; exit 1; }
                  else
                    serial=$ANDROID_SERIAL
                  fi

                  echo -n "waiting for Android to finish booting"
                  until [[ "$(adb -s "$serial" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]]; do
                    echo -n "."
                    sleep 2
                  done
                  echo

                  if ! adb -s "$serial" install -r ${apkRel}; then
                    echo "installing failed (different signing key?), reinstalling from scratch"
                    adb -s "$serial" uninstall ${appId} >/dev/null 2>&1 || true
                    adb -s "$serial" install ${apkRel}
                  fi
                  adb -s "$serial" shell am start -n ${activity}
                  echo "template is running on $serial; press Ctrl-C to shut the emulator down"

                  if [[ -n ''${emulator_pid:-} ]]; then
                    wait "$emulator_pid"
                  fi
                '';
              }
            }/bin/template-emulator-${profileLower}";
            meta.description =
              if release then
                "Boot an Android emulator (x86_64), install the release APK and launch it"
              else
                "Boot an Android emulator (x86_64), install the debug APK and launch it";
          };

        coreApps = {
          build-debug = mkBuildApp { release = false; };
          build-release = mkBuildApp { release = true; };
          sign = {
            type = "app";
            program = "${signScript}/bin/template-sign";
            meta.description = "Sign an APK or AAB with your keystore or a PKCS#11 token (YubiKey)";
          };
          install-debug = mkInstallApp { release = false; };
          install-release = mkInstallApp { release = true; };
          run = runApp;
          test = testApp;
          lint = lintApp;
        };

        emulatorApps = {
          emulator-debug = mkEmulatorApp { release = false; };
          emulator-release = mkEmulatorApp { release = true; };
        };

        devShell = pkgs.mkShell {
          name = "template";

          packages = [
            rust
            cargoNdk
            hostCc
            gradle
            jdk
            sdk.androidsdk # adb, sdkmanager, aapt2, apksigner, ...
            pkgs.pkg-config
            pkgs.android-tools
            # PKCS#11/YubiKey signing: pkcs11-tool, ykman, pcsc_scan.
            pkgs.opensc
            pkgs.yubico-piv-tool
            pkgs.pcsc-tools
          ]
          ++ linuxDeps;

          env = {
            JAVA_HOME = jdk.home;
            ANDROID_HOME = androidHome sdk;
            ANDROID_SDK_ROOT = androidHome sdk;
            ANDROID_NDK_HOME = ndkHome sdk;
            ANDROID_NDK_ROOT = ndkHome sdk;
            GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${buildTools sdk}/aapt2";
            CARGO_BUILD_JOBS = "2";
            PKG_CONFIG_PATH = lib.makeSearchPath "lib/pkgconfig" (map lib.getDev linuxDeps);
          }
          // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
            LD_LIBRARY_PATH = lib.makeLibraryPath linuxDeps;
          };

          shellHook = ''
            export PATH="$ANDROID_HOME/platform-tools:${buildTools sdk}:$PATH"
            export CARGO_BUILD_JOBS=''${CARGO_BUILD_JOBS:-2}
            export ANDROID_AVD_HOME="$PWD/.android/avd"

            echo "template dev shell"
            echo "  rust:    $(rustc --version)"
            echo "  sdk:     $ANDROID_HOME"
            echo "  ndk:     $ANDROID_NDK_HOME"
            if command -v adb >/dev/null; then
              echo "  devices: $(adb devices | tail -n +2 | grep -c 'device$' || true)"
            fi
          '';
        };
      in
      {
        apps =
          coreApps
          // {
            # Short aliases: build/install/default use the release variants.
            build = coreApps.build-release;
            install = coreApps.install-release;
            apk = coreApps.build-release;
            apk-debug = coreApps.build-debug;
            apk-release = coreApps.build-release;
            release = coreApps.build-release;
            default = coreApps.build-release;
          }
          // lib.optionalAttrs (system == "x86_64-linux") (
            emulatorApps // { emulator = emulatorApps.emulator-release; }
          );

        devShells.default = devShell;
        formatter = pkgs.nixfmt;
      }
    );
}
