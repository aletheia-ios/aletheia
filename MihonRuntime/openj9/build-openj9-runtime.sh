#!/bin/sh
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")
jvm_ios=${ONEECHAN_RUNTIME_DIR:-$root/.build/oneechan-runtime/jvm-ios}
work="$jvm_ios/work"
jdk_headers="$work/openj9-jdk21/build/macosx-aarch64-openj9-release/images/jdk/include"
out="$root/out/openj9"
mkdir -p "$out/slices"

libs=
for slice in iphoneos:ios iphonesimulator:ios-simulator; do
    sdk=${slice%%:*}
    case $sdk in
        iphoneos) triple=arm64-apple-ios26.0 ;;
        iphonesimulator) triple=arm64-apple-ios26.0-simulator ;;
    esac
    prelinked="$work/openj9-ios/$sdk/prelinked"
    dir="$out/slices/$sdk"
    mkdir -p "$dir"
    clang -target "$triple" -isysroot "$(xcrun --sdk "$sdk" --show-sdk-path)" -O2 \
        -I"$root/include" -I"$jdk_headers" -I"$jdk_headers/darwin" \
        -c "$here/aletheia_jvm_openj9.c" -o "$dir/shim.o"
    libtool -static -o "$dir/libaletheia_jvm_openj9.a" "$dir/shim.o" "$prelinked/libopenj9.a"
    libs="$libs -library $dir/libaletheia_jvm_openj9.a -headers $root/include"
    sed "s|-force_load [^ ]*libopenj9.a|-force_load libaletheia_jvm_openj9.a|" "$prelinked/link-flags.txt" > "$out/link-flags-$sdk.txt"
done

rm -rf "$out/AletheiaJVM-OpenJ9.xcframework"
xcodebuild -create-xcframework $libs -output "$out/AletheiaJVM-OpenJ9.xcframework"
{
    for sdk in iphoneos iphonesimulator; do
        echo "[sdk=$sdk*] $(cat "$out/link-flags-$sdk.txt")"
    done
} > "$out/link-flags.txt"
