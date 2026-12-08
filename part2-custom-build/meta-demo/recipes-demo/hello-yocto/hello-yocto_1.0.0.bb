# BitBake Recipe: hello-yocto
#
# This recipe demonstrates the core Yocto concepts:
#   - SRC_URI:   where to get the source code
#   - inherit:   which build system to use (cmake, autotools, meson, etc.)
#   - DEPENDS:   build-time dependencies
#   - do_install: how to install files into the root filesystem
#   - systemd:   auto-start as a service on boot
#
# Recipe naming: <package>_<version>.bb → hello-yocto_1.0.0.bb

SUMMARY = "Hello Yocto - Demo C++ service for learning Yocto"
DESCRIPTION = "A simple C++17 service that prints periodic heartbeats. \
Demonstrates building a custom application with CMake, installing it \
into a Yocto image, and running it as a systemd service."
HOMEPAGE = "https://www.yoctoproject.org"
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

# Source files — local files shipped alongside this recipe
SRC_URI = " \
    file://hello-yocto.cpp \
    file://CMakeLists.txt \
    file://hello-yocto.service \
"

# Where the source ends up after unpack
S = "${WORKDIR}/sources"
UNPACKDIR = "${S}"

# Use CMake build system (like your optimus project)
inherit cmake systemd

# systemd service configuration
SYSTEMD_SERVICE:${PN} = "hello-yocto.service"
SYSTEMD_AUTO_ENABLE = "enable"

# Install the systemd unit file
do_install:append() {
    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${S}/hello-yocto.service ${D}${systemd_system_unitdir}/
}
