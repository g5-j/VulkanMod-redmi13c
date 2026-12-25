#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_REPO="Endiq-jar/VulkanMod-Android"
SOURCE_COMMIT="6339b8928c67707816360690460202a1122d0a25"
BASE_URL="https://raw.githubusercontent.com/${SOURCE_REPO}/${SOURCE_COMMIT}"

fetch_native() {
    local relative_path="$1"
    local expected_blob="$2"
    local destination="${ROOT}/linux/arm64/${relative_path}"
    local temporary="${destination}.download"

    mkdir -p "$(dirname "$destination")"
    echo "Downloading ${relative_path}..."
    curl --fail --location --retry 3 --retry-delay 2 \
        "${BASE_URL}/linux/arm64/${relative_path}" \
        --output "$temporary"

    local actual_blob
    actual_blob="$(git hash-object "$temporary")"
    if [[ "$actual_blob" != "$expected_blob" ]]; then
        rm -f "$temporary"
        echo "ERROR: Git blob hash mismatch for ${relative_path}" >&2
        echo "Expected: ${expected_blob}" >&2
        echo "Actual:   ${actual_blob}" >&2
        exit 1
    fi

    mv "$temporary" "$destination"
    echo "Verified: ${relative_path}"
}

fetch_native "org/lwjgl/shaderc/libshaderc.so" "d0a0aa3af7af46cad1683da12f89ac8cf1c5bd8f"
fetch_native "org/lwjgl/vma/liblwjgl_vma.so" "ea081584b58fe1fa89727bbedbc838b4dd378c28"

echo "Android ARM64 natives are ready."
