# Quickshell for Alpine aarch64

[Quickshell](https://quickshell.org/) is a toolkit for building desktop shells (bars, launchers,
widgets) in QML. Alpine 3.24 does not package it, so the project built version 0.3.1 for aarch64
and packaged it as an `.apk`. On the phone it runs the Claudito Shell bar and launcher
([desktop.md](desktop.md)).

## Sources of this recipe

The commands below come from the build container's own shell history, its apk database, the CMake
cache and the package metadata, all from the build on 2026-12-01 and 2026-12-02. They are the
commands that produced the package installed on the phone, in the order they ran. The only
editing: commands that just printed information were left out, and the signing steps are shown
in their final working form.

## Build environment (tested)

A rootless Podman container running the official arm64 Alpine image on a Debian 13 amd64 host,
using QEMU user-mode emulation:

```sh
# on the host (Debian)
sudo apt install podman qemu-user qemu-user-binfmt
podman run --rm --platform linux/arm64 docker.io/library/alpine:3.24.4 \
    sh -c 'uname -m; cat /etc/alpine-release; apk --print-arch'     # expect aarch64 / 3.24.4

mkdir -p ~/quickshell-build
podman run -it --name quickshell-builder --platform linux/arm64 \
    -v "$HOME/quickshell-build:/work" -w /work \
    docker.io/library/alpine:3.24.4 /bin/sh
# later sessions: podman start -ai quickshell-builder
```

Emulation is slow but works. The Quickshell compile ran with `--parallel 2`.

## Build (tested)

Inside the container:

```sh
printf '%s\n' \
    https://dl-cdn.alpinelinux.org/alpine/v3.24/main \
    https://dl-cdn.alpinelinux.org/alpine/v3.24/community \
    > /etc/apk/repositories
apk update
apk add build-base alpine-sdk git cmake samurai \
    pkgconf linux-headers \
    qt6-qtbase-dev qt6-qtbase-private-dev \
    qt6-qtdeclarative-dev qt6-qtdeclarative-private-dev \
    qt6-qtshadertools-dev qt6-qtwayland-dev \
    qt6-qtsvg-dev \
    libdrm-dev mesa-dev spirv-tools-dev \
    wayland-dev wayland-protocols vulkan-headers \
    jemalloc-dev pipewire-dev linux-pam-dev \
    polkit-dev glib-dev libxcb-dev

cd /work
git clone --depth 1 --branch v2.7.2 https://github.com/CLIUtils/CLI11.git
cmake -S CLI11 -B CLI11/build -G Ninja \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DCLI11_BUILD_TESTS=OFF \
    -DCLI11_BUILD_EXAMPLES=OFF \
    -DCLI11_BUILD_DOCS=OFF
cmake --build CLI11/build
cmake --install CLI11/build

git clone --depth 1 --branch v0.3.1 https://github.com/quickshell-mirror/quickshell.git
cd /work/quickshell
cmake -S . -B build -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DDISTRIBUTOR="Xperia Lab Alpine" \
    -DINSTALL_QMLDIR=/usr/lib/qt6/qml \
    -DCRASH_HANDLER=OFF \
    -DUSE_JEMALLOC=ON \
    -DHYPRLAND=OFF \
    -DX11=OFF \
    -DWAYLAND=ON \
    -DI3=ON \
    -DI3_IPC=ON
cmake --build build --parallel 2

mkdir -p /work/quickshell-stage
DESTDIR=/work/quickshell-stage cmake --install build --strip
```

CLI11 is a build-time dependency that Alpine 3.24 does not ship, so it is installed into the
container's `/usr` from source. Quickshell is used unmodified.

`CRASH_HANDLER=OFF` avoids the `cpptrace` dependency. The other features keep their defaults, which
the CMake cache records as on: Wayland layer shell, session lock, toplevel management and screencopy,
PipeWire, UPower, notifications, system tray, MPRIS, PAM, polkit, greetd, Bluetooth, networking,
i3/Sway IPC, sockets.

### Versions recorded in the container

| Component | Version |
|---|---|
| Alpine | 3.24.4 (aarch64) |
| GCC / G++ | 15.2.0-r5 |
| CMake | 4.2.3-r0 |
| samurai (ninja) | 1.2-r8 |
| abuild | 3.17.0-r0 |
| Qt 6 (`qt6-qtbase-dev`, `-qtdeclarative-dev`, `-qtwayland-dev`, `-qtshadertools-dev`, `-qtsvg-dev`, `-qtbase-private-dev`) | 6.11.1-r0 |
| mesa-dev | 26.1.6-r0 |
| wayland-dev / wayland-protocols | 1.25.0-r0 / 1.48-r0 |
| pipewire-dev | 1.6.8-r4 |
| Quickshell | v0.3.1, commit `1a4716cde794a59928d9d9fc15f2afc7a95de360` |
| CLI11 | v2.7.2, commit `cbd58a3696887b34c70949aef21a71735a0c2ad5` |

## Packaging (tested)

[packaging/quickshell/APKBUILD](../packaging/quickshell/APKBUILD) does not build anything: its
`package()` copies the staged install from `/work/quickshell-stage`. Place it in
`/work/aports/quickshell/` and, in that directory:

```sh
abuild-keygen -a -n -i
KEY=$(ls /root/.abuild/*.rsa)
printf 'PACKAGER_PRIVKEY="%s"\n' "$KEY" >> /root/.abuild/abuild.conf
mkdir -p /work/packages
abuild -F -P /work/packages
cp "$KEY.pub" /work/packages/
```

`-F` is needed because the container runs abuild as root. The key was generated without a packager
name, which is why the key file is called `-6b1015da.rsa` and the package says `packager = Unknown`.
Set `PACKAGER="Name <address>"` in `/root/.abuild/abuild.conf` before `abuild-keygen` to avoid that.
**The private key stays in the container; never copy it out or commit it.**

Result: `packages/aports/aarch64/quickshell-0.3.1-r0.apk`, 6.8 MB installed:
`/usr/bin/quickshell` (stripped, musl), the `qs` symlink, QML modules under
`/usr/lib/qt6/qml/Quickshell`, a desktop file and an icon.

The APKBUILD pins `qt6-qtbase`, `qt6-qtbase-wayland`, `qt6-qtdeclarative` and `qt6-qtwayland` to
`=6.11.1-r0`. Quickshell uses private Qt APIs and must be rebuilt for every Qt release. The pin
keeps apk from upgrading Qt underneath it. After a Qt update in
Alpine, rebuild Quickshell, then upgrade both together. The phone has Qt 6.11.1-r0 installed.

## Installing on the phone

The project copied the `.apk` and the public key (`-6b1015da.rsa.pub`) to the phone with `scp`, and the
package is installed there. The commands run on the phone were not recorded; the standard way is,
as root:

```sh
cp ./*.rsa.pub /etc/apk/keys/
apk add ./quickshell-0.3.1-r0.apk
```

## Not done

A self-contained APKBUILD that downloads the source and builds it in `build()` would be the clean
way. It has not been written.
