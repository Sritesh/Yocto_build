#!/usr/bin/env bash
# =============================================================================
# Build a Custom Yocto Linux Image (inside Docker on macOS)
#
# This script:
#   1. Builds a Docker container with all Yocto host dependencies
#   2. Copies our custom layer (meta-demo) into the build
#   3. Configures Yocto (local.conf, bblayers.conf) for QEMU aarch64
#   4. Runs BitBake to build the image
#   5. Extracts the kernel + rootfs for booting in QEMU
#
# Usage:
#   bash build-custom-image.sh          # full build (~2-4 hours first time)
#   bash build-custom-image.sh --shell  # drop into the build container
#
# Prerequisites: Docker Desktop running
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
IMAGE_NAME="yocto-builder"
CONTAINER_NAME="yocto-build"
OUTPUT_DIR="${SCRIPT_DIR}/output"
# Persistent volume for Yocto build cache (~50-80 GB)
VOLUME_NAME="yocto-build-cache"

RED='\033[0;31m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'; NC='\033[0m'

info()  { echo -e "${CYAN}==> $*${NC}"; }
ok()    { echo -e "${GREEN}==> $*${NC}"; }
fail()  { echo -e "${RED}==> $*${NC}"; exit 1; }

# --- Check Docker ---
if ! docker info > /dev/null 2>&1; then
    fail "Docker is not running. Start Docker Desktop first."
fi

# --- Build the Yocto builder image ---
info "Building Yocto builder Docker image..."
docker build -t "${IMAGE_NAME}" -f "${SCRIPT_DIR}/Dockerfile.yocto-builder" "${SCRIPT_DIR}" 2>&1 | tail -5

# --- Create persistent volume (avoids re-downloading + re-compiling) ---
if ! docker volume inspect "${VOLUME_NAME}" > /dev/null 2>&1; then
    info "Creating persistent Docker volume: ${VOLUME_NAME}"
    docker volume create "${VOLUME_NAME}"
fi

# --- Shell mode ---
if [[ "${1:-}" == "--shell" ]]; then
    info "Dropping into Yocto build shell..."
    echo "  Run: bitbake demo-image"
    echo "  Your custom layer is at: /home/builder/yocto/meta-demo/"
    docker run -it --rm \
        --name "${CONTAINER_NAME}" \
        -v "${VOLUME_NAME}:/home/builder/yocto/build" \
        -v "${SCRIPT_DIR}/meta-demo:/home/builder/yocto/meta-demo:ro" \
        "${IMAGE_NAME}" \
        /bin/bash -c '
            cd /home/builder/yocto
            source poky/oe-init-build-env build

            # --- Auto-configure on first run ---
            if ! grep -q "meta-demo" conf/bblayers.conf 2>/dev/null; then
                echo "==> First run: configuring build..."

                # Add our custom layer
                bitbake-layers add-layer /home/builder/yocto/meta-demo

                # Configure for QEMU aarch64
                cat >> conf/local.conf << "LOCALCONF"

# === Custom Demo Configuration ===
MACHINE = "qemuarm64"
DISTRO = "poky"

# Speed up the build
BB_NUMBER_THREADS = "4"
PARALLEL_MAKE = "-j 4"

# Use systemd as init manager
INIT_MANAGER = "systemd"

# Keep download cache in the volume
DL_DIR = "${TOPDIR}/downloads"
SSTATE_DIR = "${TOPDIR}/sstate-cache"

# Generate ext4 image for QEMU
IMAGE_FSTYPES = "ext4"
LOCALCONF

                echo "==> Configuration complete."
            fi

            echo ""
            echo "==================================================="
            echo "  Yocto Build Environment Ready"
            echo "  MACHINE = qemuarm64"
            echo "  DISTRO  = poky"
            echo ""
            echo "  Build the image:  bitbake demo-image"
            echo "  Build one recipe: bitbake hello-yocto"
            echo "  Dev shell:        bitbake hello-yocto -c devshell"
            echo "  Clean recipe:     bitbake hello-yocto -c clean"
            echo "==================================================="
            echo ""
            exec bash
        '
    exit 0
fi

# --- Full automated build ---
info "Starting full Yocto build (this takes 2-4 hours on first run)..."
mkdir -p "${OUTPUT_DIR}"

docker run --rm \
    --name "${CONTAINER_NAME}" \
    -v "${VOLUME_NAME}:/home/builder/yocto/build" \
    -v "${SCRIPT_DIR}/meta-demo:/home/builder/yocto/meta-demo:ro" \
    -v "${OUTPUT_DIR}:/output" \
    "${IMAGE_NAME}" \
    /bin/bash -c '
        set -euo pipefail
        cd /home/builder/yocto
        source poky/oe-init-build-env build

        # --- Configure ---
        if ! grep -q "meta-demo" conf/bblayers.conf 2>/dev/null; then
            bitbake-layers add-layer /home/builder/yocto/meta-demo

            cat >> conf/local.conf << "LOCALCONF"

# === Custom Demo Configuration ===
MACHINE = "qemuarm64"
DISTRO = "poky"
BB_NUMBER_THREADS = "4"
PARALLEL_MAKE = "-j 4"
INIT_MANAGER = "systemd"
DL_DIR = "${TOPDIR}/downloads"
SSTATE_DIR = "${TOPDIR}/sstate-cache"
IMAGE_FSTYPES = "ext4"
LOCALCONF
        fi

        # --- Build ---
        echo "==> Building demo-image (this will take a while)..."
        bitbake demo-image

        # --- Extract artifacts ---
        echo "==> Extracting build artifacts..."
        DEPLOY_DIR="tmp/deploy/images/qemuarm64"
        cp "${DEPLOY_DIR}"/Image--*-qemuarm64-*.bin /output/Image-qemuarm64.bin 2>/dev/null || \
            cp "${DEPLOY_DIR}"/Image /output/Image-qemuarm64.bin
        cp "${DEPLOY_DIR}"/demo-image-qemuarm64*.ext4 /output/rootfs.ext4 2>/dev/null || \
            cp "${DEPLOY_DIR}"/demo-image-qemuarm64.ext4 /output/rootfs.ext4

        echo "==> Build complete! Artifacts in /output/"
        ls -lh /output/
    '

ok "Build complete! Artifacts:"
ls -lh "${OUTPUT_DIR}/"

# --- Create boot script for the custom image ---
cat > "${OUTPUT_DIR}/boot-custom-image.sh" << 'BOOTSCRIPT'
#!/usr/bin/env bash
# Boot the custom-built Yocto image in QEMU
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
KERNEL="${SCRIPT_DIR}/Image-qemuarm64.bin"
ROOTFS="${SCRIPT_DIR}/rootfs.ext4"

echo "==> Booting Custom Yocto Image — qemuarm64"
echo "    Login: root (no password)"
echo "    Exit:  Ctrl-A then X"
echo ""

exec qemu-system-aarch64 \
    -machine virt \
    -cpu cortex-a57 \
    -m 512 \
    -kernel "${KERNEL}" \
    -drive file="${ROOTFS}",format=raw,if=virtio \
    -append "root=/dev/vda rw console=ttyAMA0" \
    -netdev user,id=net0,hostfwd=tcp::2222-:22 \
    -device virtio-net-pci,netdev=net0 \
    -device virtio-rng-pci \
    -nographic
BOOTSCRIPT
chmod +x "${OUTPUT_DIR}/boot-custom-image.sh"

echo ""
ok "To boot the custom image:"
echo "    bash ${OUTPUT_DIR}/boot-custom-image.sh"
echo ""
echo "Once booted, verify your service:"
echo "    systemctl status hello-yocto"
echo "    journalctl -u hello-yocto -f"
