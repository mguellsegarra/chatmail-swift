#!/bin/bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
work="$root/core-build"
vendor="$root/Vendor"
bundle=CDeltaChat.xcframework
pin=7411de1fd65c19b418146e62f065a460d1f792e1
tag=v2.72.0
src="$work/core-$tag"
export PATH="$HOME/.cargo/bin:$PATH"
export RUSTUP_TOOLCHAIN=1.91.1
export IPHONEOS_DEPLOYMENT_TARGET=26.0
# Not MACOSX_DEPLOYMENT_TARGET: it also reaches host proc-macros, which dyld then rejects (misaligned LINKEDIT).
# Rust code defaults to macOS 11; this keeps the C dependencies (sqlite, ring, openssl) at the package minimum.
export CFLAGS_aarch64_apple_darwin=-mmacosx-version-min=15.0

if (( $# > 1 )) || [[ $# == 1 && $1 != --force ]]; then
    echo "Usage: $0 [--force]" >&2
    exit 2
fi
mkdir -p "$work" "$vendor"
# Serialize checkout and publication when two builds run at once.
exec 9>"$work/build.lock"
lockf 9
if [[ ${1-} != --force && -f "$vendor/BUILD-INFO.txt" && -d "$vendor/$bundle" ]] &&
    grep -Fxq "revision $pin" "$vendor/BUILD-INFO.txt" &&
    (cd "$vendor" && sed -n '/^[0-9a-f]\{64\}  /p' BUILD-INFO.txt | shasum -a 256 -c --status); then
    echo "$bundle matches $tag"
    exit 0
fi
if [[ ! -d "$src/.git" ]]; then
    git clone --depth 1 --branch "$tag" https://github.com/chatmail/core.git "$src"
fi
cd "$src"
[[ $(git rev-parse HEAD) == "$pin" ]] || { echo "Unexpected core revision in $src" >&2; exit 1; }
[[ -z $(git status --porcelain) ]] || { echo "Core source tree has local modifications" >&2; exit 1; }
stage=$(mktemp -d "$work/package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
headers="$stage/Headers"
mkdir "$headers"
cp deltachat-ffi/deltachat.h "$headers/"
printf 'module CDeltaChat {\n  header "deltachat.h"\n  export *\n}\n' > "$headers/module.modulemap"
args=()
info="$stage/BUILD-INFO.txt"
printf 'revision %s\n' "$pin" > "$info"
rustc -Vv >> "$info"
xcodebuild -version >> "$info"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$work/target}"
for triple in aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin; do
    cargo build --locked --release -p deltachat_ffi --target "$triple"
    cargo rustc --locked --release -p deltachat_ffi --target "$triple" -- --print native-static-libs 2>&1 | tee "$stage/$triple.log"
    printf '%s ' "$triple" >> "$info"
    grep 'native-static-libs:' "$stage/$triple.log" | tail -1 >> "$info"
    args+=(-library "$CARGO_TARGET_DIR/$triple/release/libdeltachat.a" -headers "$headers")
done
xcodebuild -create-xcframework "${args[@]}" -output "$stage/$bundle"
(cd "$stage" && find "$bundle" -type f | LC_ALL=C sort | while read -r file; do shasum -a 256 "$file"; done) >> "$info"
# Replace only our generated output, after both slices and their manifest are ready.
if [[ -e "$vendor/$bundle" ]]; then mv "$vendor/$bundle" "$stage/previous"; fi
mv "$stage/$bundle" "$vendor/"
mv "$info" "$vendor/"
# Zip for the GitHub release; Package.swift needs this checksum.
rm -f "$vendor/$bundle.zip"
(cd "$vendor" && ditto -c -k --keepParent "$bundle" "$bundle.zip")
swift package --package-path "$root" compute-checksum "$vendor/$bundle.zip"
