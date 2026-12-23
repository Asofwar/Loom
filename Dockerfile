FROM swift:6.2.3-noble
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y curl git build-essential pkg-config zlib1g-dev libasound2-dev libxcb1-dev libxcb-randr0-dev libxcb-xfixes0-dev libxkbcommon-dev libxkbcommon-x11-dev libx11-xcb-dev libfontconfig-dev libwayland-dev mesa-vulkan-drivers fonts-dejavu-core
RUN curl -sSf https://static.rust-lang.org/rustup/dist/x86_64-unknown-linux-gnu/rustup-init -o /tmp/rustup-init && chmod +x /tmp/rustup-init && /tmp/rustup-init -y --profile minimal --default-toolchain 1.100.0
ENV PATH=/root/.cargo/bin:$PATH
COPY check.sh /check.sh
