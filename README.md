# Yocto Build System — Hands-On Demo

This demo walks you through the complete Yocto workflow in two parts:

1. **Part 1**: Boot a pre-built Yocto image in QEMU (5 minutes)
2. **Part 2**: Build a custom Yocto image with your own C++ service (2-4 hours first build)

## Prerequisites

- macOS with Docker Desktop running
- QEMU installed: `brew install qemu`

---

## Part 1: Boot a Pre-Built Yocto Image

This boots the official **Yocto 5.3 (Styhead)** image for QEMU ARM64.
The image is already downloaded and ready.

```bash
cd part1-prebuilt
bash boot-yocto.sh --nographic
```

**What you'll see:**
```
[    0.000000] Booting Linux on physical CPU 0x0000000000 [0x411fd070]
[    0.000000] Linux version 6.16.11 ...
...
Poky (Yocto Project Reference Distro) 5.3 qemuarm64 ttyAMA0

qemuarm64 login: root        <-- type "root", no password
```

**Things to explore once logged in:**

```bash
# Check the kernel version
uname -a

# See what's running
ps aux

# Check systemd services
systemctl list-units --type=service

# Look at the filesystem
df -h
cat /etc/os-release

# Check what packages are installed
cat /var/lib/opkg/status | grep "Package:" | head -20

# Network
ip addr
ping -c 3 google.com    # works via QEMU user-mode networking

# Exit QEMU
# Press: Ctrl-A then X
```

**SSH into the running image** (from another terminal):
```bash
ssh -p 2222 root@localhost
```

---

## Part 2: Build a Custom Yocto Image

This builds a complete Linux image from source using Yocto/BitBake,
including a custom C++ service (`hello-yocto`) that runs as a systemd service.

### What we're building

```
meta-demo/                          <-- Our custom Yocto layer
├── conf/
│   └── layer.conf                  <-- Layer registration
└── recipes-demo/
    ├── hello-yocto/
    │   ├── hello-yocto_1.0.0.bb    <-- BitBake recipe (THE key file)
    │   └── files/
    │       ├── hello-yocto.cpp     <-- Our C++ application
    │       ├── CMakeLists.txt      <-- CMake build (like optimus)
    │       └── hello-yocto.service <-- systemd unit file
    └── images/
        └── demo-image.bb           <-- Image recipe (what goes in the OS)
```

### Option A: Interactive Shell (recommended for learning)

```bash
cd part2-custom-build
bash build-custom-image.sh --shell
```

This drops you into a configured Yocto build environment. You can:

```bash
# Build just the hello-yocto recipe (fast — a few minutes)
bitbake hello-yocto

# See what BitBake does step-by-step
bitbake hello-yocto -c fetch      # download sources
bitbake hello-yocto -c unpack     # extract
bitbake hello-yocto -c configure  # cmake configure
bitbake hello-yocto -c compile    # cmake build (cross-compile!)
bitbake hello-yocto -c install    # install into staging
bitbake hello-yocto -c package    # create .deb/.rpm/.ipk
bitbake hello-yocto -c devshell   # drop into cross-compile shell

# Build the full image (2-4 hours first time, minutes after cache)
bitbake demo-image

# Explore the build
ls tmp/deploy/images/qemuarm64/    # built images
ls tmp/deploy/deb/aarch64/         # built packages
```

### Option B: Automated Full Build

```bash
cd part2-custom-build
bash build-custom-image.sh
```

This runs the full build unattended. Output goes to `output/`.

### Boot the Custom Image

After the build completes:

```bash
bash output/boot-custom-image.sh
```

Once booted, verify your custom service:

```bash
# Check hello-yocto is running
systemctl status hello-yocto

# Watch the heartbeat logs
journalctl -u hello-yocto -f

# You should see:
#   ============================================
#     hello-yocto v1.0.0
#     Custom Yocto Demo Service
#     Kernel: Linux version 6.16.11
#     Built with: Yocto Project (BitBake + OE-Core)
#   ============================================
#   [2026-12-08 10:00:05] heartbeat #1 — service running OK
#   [2026-12-08 10:00:10] heartbeat #2 — service running OK

# Stop/start the service
systemctl stop hello-yocto
systemctl start hello-yocto

# Check the binary
file /usr/bin/hello-yocto
# ELF 64-bit LSB pie executable, ARM aarch64 ...

# Run it manually
/usr/bin/hello-yocto
```

---

## Anatomy of a BitBake Recipe

The recipe `hello-yocto_1.0.0.bb` is the central piece. Here's what each part does:

```bitbake
# METADATA — describes the package
SUMMARY = "Hello Yocto - Demo C++ service"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=..."

# SOURCE — where to get the code
SRC_URI = "file://hello-yocto.cpp \       # local files
           file://CMakeLists.txt \
           file://hello-yocto.service"
# For a git repo, you'd use:
# SRC_URI = "git://github.com/user/repo.git;branch=main;protocol=https"
# SRCREV = "abc123..."

# BUILD SYSTEM — how to compile
inherit cmake          # tells BitBake to use CMake (configure/make/install)
inherit systemd        # adds systemd service integration

# DEPENDENCIES
# DEPENDS = "protobuf zeromq openssl"    # build-time deps (if needed)
# RDEPENDS:${PN} = "libprotobuf"        # runtime deps (if needed)

# INSTALL — what goes into the rootfs
do_install:append() {
    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${S}/hello-yocto.service ${D}${systemd_system_unitdir}/
}

# SYSTEMD — auto-start on boot
SYSTEMD_SERVICE:${PN} = "hello-yocto.service"
SYSTEMD_AUTO_ENABLE = "enable"
```

### Recipe naming convention

```
hello-yocto_1.0.0.bb
└──────────┘ └───┘
  package    version
  name       (PN_PV)
```

---

## Key Yocto Commands Reference

| Command | What it does |
|---|---|
| `bitbake <recipe>` | Build a single recipe |
| `bitbake <image>` | Build a complete OS image |
| `bitbake <recipe> -c devshell` | Drop into cross-compile shell |
| `bitbake <recipe> -c clean` | Clean a recipe's build |
| `bitbake <recipe> -c cleansstate` | Deep clean (re-download + rebuild) |
| `bitbake <recipe> -e` | Show all variables for a recipe |
| `bitbake-layers show-layers` | List active layers |
| `bitbake-layers show-recipes` | List all available recipes |
| `bitbake-layers add-layer <path>` | Add a layer to the build |

---

## Directory Structure After Build

```
yocto/
├── poky/                           # Yocto reference distribution
│   ├── meta/                       # OE-Core recipes
│   ├── meta-poky/                  # Poky distro config
│   └── bitbake/                    # Build engine
├── meta-demo/                      # YOUR custom layer
│   └── recipes-demo/
│       ├── hello-yocto/            # Your app recipe
│       └── images/                 # Your image recipe
└── build/                          # Build output
    ├── conf/
    │   ├── local.conf              # Machine, distro, parallelism
    │   └── bblayers.conf           # Active layers
    └── tmp/
        ├── deploy/
        │   ├── images/qemuarm64/   # Kernel + rootfs images
        │   └── deb/aarch64/        # Built packages
        ├── work/                   # Per-recipe build dirs
        ├── sstate-cache/           # Shared state cache (speeds rebuilds)
        └── downloads/              # Source tarballs cache
```
