# Custom Yocto Image Recipe
#
# This defines what goes into our custom Linux image:
#   - Base system (busybox, glibc, kernel)
#   - SSH server for remote access
#   - Our custom hello-yocto service
#
# Build with: bitbake demo-image

SUMMARY = "Custom Demo Yocto Image"
DESCRIPTION = "A minimal Yocto Linux image with a custom C++ service"

# Start from core-image-base (kernel + init + basic userspace)
inherit core-image

# Add our custom packages
IMAGE_INSTALL += " \
    hello-yocto \
    openssh-sshd \
    openssh-sftp-server \
    htop \
    tree \
    vim-tiny \
    procps \
    net-tools \
    iproute2 \
"

# Allow root login without password (dev convenience, never in production!)
IMAGE_FEATURES += "debug-tweaks ssh-server-openssh"

# Set a reasonable rootfs size
IMAGE_ROOTFS_EXTRA_SPACE = "524288"
