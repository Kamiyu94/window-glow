#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="WindowGlow"
BUILD_DIR="${ROOT_DIR}/build"
APP_BUNDLE="${BUILD_DIR}/${APP_NAME}.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"

echo "==> Building ${APP_NAME} (Release)..."
mkdir -p "${MACOS_DIR}"

if command -v swift >/dev/null 2>&1 && swift build --version >/dev/null 2>&1; then
    swift build -c release --package-path "${ROOT_DIR}"
    BIN_PATH="$(swift build -c release --package-path "${ROOT_DIR}" --show-bin-path)/${APP_NAME}"
    cp "${BIN_PATH}" "${MACOS_DIR}/${APP_NAME}"
else
    swiftc -O \
        -sdk "$(xcrun --show-sdk-path)" \
        "${ROOT_DIR}"/Sources/WindowGlow/*.swift \
        -o "${MACOS_DIR}/${APP_NAME}"
fi

cp "${ROOT_DIR}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
mkdir -p "${CONTENTS_DIR}/Resources"
cp "${ROOT_DIR}/Resources/WindowGlow.icns" "${CONTENTS_DIR}/Resources/"
chmod +x "${MACOS_DIR}/${APP_NAME}"

# 將圖示與執行檔一起簽章。
codesign --force --sign - "${APP_BUNDLE}"
codesign --verify --strict "${APP_BUNDLE}"

echo "==> Successfully built: ${APP_BUNDLE}"
echo "    Run with: open \"${APP_BUNDLE}\""
