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
chmod +x "${MACOS_DIR}/${APP_NAME}"

# Ad-hoc 簽章，避免本機執行時出現簽章警告
codesign --force --deep --sign - "${APP_BUNDLE}" >/dev/null 2>&1 || true

echo "==> Successfully built: ${APP_BUNDLE}"
echo "    Run with: open \"${APP_BUNDLE}\""
