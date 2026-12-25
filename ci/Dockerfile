# The one toolchain for the checks: CI runs its job in this image, and scripts/ci-local.sh runs the same image on a
# developer machine, so a CI failure reproduces locally and a local pass means a CI pass. Same base as the old CI runner
# (Ubuntu 24.04: GCC 13 and its clazy; clang-tidy and clang-format are pinned in requirements-dev.txt). Build it with scripts/ci-local.sh --build; publish it for CI
# with --push (only when this file or requirements-dev.txt changes).
FROM ubuntu:24.04

# Links the package to this repository on GitHub.
LABEL org.opencontainers.image.source="https://github.com/figachit/vaata"

ARG QT_VERSION=6.11.3
ARG SDL_VERSION=3.2.26
ARG SDL_SHA256=dad488474a51a0b01d547cd2834893d6299328d2e30f479a3564088b5476bae2
ENV DEBIAN_FRONTEND=noninteractive

# Build tools, the libraries the app links, what Qt itself needs to start (offscreen is enough for the tests), and the
# linters. Node is for the repo tests that load release.config.cjs.
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential cmake ninja-build pkg-config git curl ca-certificates ccache mold \
        python3 python3-pip python3-venv nodejs \
        libmpv-dev libavformat-dev libavcodec-dev libswscale-dev libavutil-dev \
        libgl-dev libegl-dev libxkbcommon-dev libfontconfig1 libdbus-1-3 libglib2.0-0t64 libxcb-cursor0 \
        clazy \
    && rm -rf /var/lib/apt/lists/*

# Python tools, pinned in requirements-dev.txt (clang-format, clang-tidy, gcovr, lefthook) and aqt for Qt.
COPY requirements-dev.txt /tmp/requirements-dev.txt
RUN python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir -r /tmp/requirements-dev.txt aqtinstall \
    && /opt/venv/bin/aqt install-qt linux desktop ${QT_VERSION} linux_gcc_64 -m qtmultimedia qtshadertools -O /opt/Qt \
    # Qt's static helper libraries (1.4 GB) and SBOMs are not linked by this build; the image pulls faster without them.
    && find /opt/Qt/${QT_VERSION}/gcc_64/lib -name '*.a' -delete && rm -rf /opt/Qt/${QT_VERSION}/gcc_64/sbom \
    && rm -rf /root/.cache /tmp/requirements-dev.txt

# SDL3 is not packaged for Ubuntu 24.04: its joystick parts, built once (console build, no window system).
RUN curl -sSfL -o /tmp/sdl3.tar.gz https://github.com/libsdl-org/SDL/releases/download/release-${SDL_VERSION}/SDL3-${SDL_VERSION}.tar.gz \
    && echo "${SDL_SHA256}  /tmp/sdl3.tar.gz" | sha256sum -c - \
    && tar xzf /tmp/sdl3.tar.gz -C /tmp \
    && cmake -S /tmp/SDL3-${SDL_VERSION} -B /tmp/sdl3-build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/opt/sdl3 \
        -DSDL_UNIX_CONSOLE_BUILD=ON -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF -DSDL_VIDEO=OFF -DSDL_AUDIO=OFF -DSDL_RENDER=OFF -DSDL_GPU=OFF -DSDL_CAMERA=OFF \
    && cmake --build /tmp/sdl3-build && cmake --install /tmp/sdl3-build \
    && rm -rf /tmp/sdl3*

ENV QT_ROOT_DIR=/opt/Qt/${QT_VERSION}/gcc_64 \
    PKG_CONFIG_PATH=/opt/sdl3/lib/pkgconfig:/opt/sdl3/lib64/pkgconfig \
    QT_QPA_PLATFORM=offscreen
ENV CMAKE_PREFIX_PATH=${QT_ROOT_DIR} \
    LD_LIBRARY_PATH=${QT_ROOT_DIR}/lib \
    QML2_IMPORT_PATH=${QT_ROOT_DIR}/qml \
    QT_PLUGIN_PATH=${QT_ROOT_DIR}/plugins \
    PATH=/opt/venv/bin:${QT_ROOT_DIR}/bin:${PATH}

# Ubuntu's clazy uses an older clang that can't parse newer GCC headers: it gets GCC 13's, the compiler this image builds with.
ENV CLAZY_ARGS="--extra-arg=-nostdinc++ --extra-arg=-isystem/usr/include/c++/13 --extra-arg=-isystem/usr/include/x86_64-linux-gnu/c++/13 --extra-arg=-isystem/usr/include/c++/13/backward"

# The mounted repo belongs to another user inside the container.
RUN git config --system --add safe.directory '*'
