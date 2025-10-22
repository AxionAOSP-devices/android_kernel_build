#!/usr/bin/env bash
set -euo pipefail

KERNEL_DIR="$(pwd)/android-kernel"
MANIFEST_URL="${MANIFEST_URL:-https://github.com/AxionAOSP-devices/android_kernel_manifest-6.1}"
BAZEL_CONFIG="${BAZEL_CONFIG:-fast}"
BAZEL_TARGET="${BAZEL_TARGET:-//common:kernel_aarch64_dist}"
OUT_DIR="$(pwd)/out"
MARKER_FILE="$KERNEL_DIR/.envsetup_done"

log()   { echo "[INFO]  $*"; }
warn()  { echo "[WARN]  $*"; }
error() { echo "[ERROR] $*" >&2; exit 1; }

check_command() {
    command -v "$1" >/dev/null 2>&1 || error "$1 not found. Please install it first."
}

kernelSync() {
    log "Syncing Android kernel source..."
    check_command repo

    mkdir -p "$KERNEL_DIR"
    cd "$KERNEL_DIR" || error "Cannot enter directory: $KERNEL_DIR"

    if [ ! -d ".repo" ]; then
        log "Initializing repo manifest: $MANIFEST_URL"
        repo init -u "$MANIFEST_URL"
    else
        log "Repo already initialized. Skipping init."
    fi

    log "Running repo sync..."
    repo sync -c --force-sync -j"$(nproc --all)" || error "Repo sync failed"

    log "Kernel source synced successfully."
    touch "$MARKER_FILE"
}

buildKernel() {
    log "Starting kernel build..."
    check_command bazel
    cd "$KERNEL_DIR" || error "Cannot enter directory: $KERNEL_DIR"

    tools/bazel build --config="$BAZEL_CONFIG" --lto=thin "$BAZEL_TARGET" || error "Kernel build failed"
    log "Kernel build completed."

    copyLZ4
}

copyOut() {
    log "Copying output to $OUT_DIR..."
    mkdir -p "$OUT_DIR"

    local BAZEL_ROOT
    BAZEL_ROOT=$(tools/bazel info output_path 2>/dev/null || true)
    if [ -z "$BAZEL_ROOT" ]; then
        warn "Could not detect Bazel output path, using default fallback."
        BAZEL_ROOT="$KERNEL_DIR/out/bazel/output_user_root"
    fi

    local IMAGE_PATH
    IMAGE_PATH=$(find "$BAZEL_ROOT" -type f -path "*/bazel-out/*/bin/common/kernel_aarch64/Image.lz4" -print -quit 2>/dev/null || true)

    if [[ -n "$IMAGE_PATH" && -f "$IMAGE_PATH" ]]; then
        cp "$IMAGE_PATH" "$OUT_DIR/"
        log "Copied Image.lz4 to $OUT_DIR/"
    else
        warn "Image.lz4 not found in Bazel output."
    fi
}

log "Kernel environment loaded."
log "commands:"
echo "  kernelSync    - Sync kernel source"
echo "  buildKernel   - Build kernel and copy outputs"
echo "  copyLZ4       - Copy built LZ4"

