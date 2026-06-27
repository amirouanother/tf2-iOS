#!/bin/sh
# Build Source Engine for iOS (arm64)
# Runs on macOS with Xcode installed

set -e

echo "=== iOS Build Script ==="
echo ""

# Update submodules
git submodule init && git submodule update

# Build thirdparty libraries for iOS
echo "--- Building thirdparty libraries ---"
(cd thirdparty && ./build-ios.sh)

echo "--- Configuring waf for iOS arm64 ---"

# Configure and build for iOS
# --ios=arch,min_version  uses Xcode's clang for iOS cross-compilation
# --togles enables OpenGL ES renderer
# --use-sdl=1 enables SDL (SDL2 supports iOS natively)
./waf configure -T debug --ios=arm64,12.0 --togles --use-sdl=1 --disable-warns $* &&
./waf build
