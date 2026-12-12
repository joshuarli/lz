# Toolchain bump: edit rust-toolchain.toml only; this image reads the channel
# from it. Bump RUSTUP_VERSION (plus its checksums) separately.
FROM oci.17166969.xyz/fleet/alpine@sha256:2d75a80170d9754876d0afe00242df944d95f78d69098c39b1651fcb5aa789c4
ADD --checksum=sha256:720a05ea4b6dbac75d19bb8fd9540e5083a429f0023aeb2bb08f19f97a1eb8dd https://mirror.17166969.xyz/current/alpine/keys/stuff-078fd572.rsa.pub /etc/apk/keys/stuff-078fd572.rsa.pub
COPY --from=oci.17166969.xyz/owned-tools@sha256:17b15658eaa48a259182d74f7b3cef5269a3f706f88a29ac07ce511db32ede1e /opt/laputa /opt/laputa
ENV PATH=$PATH:/opt/laputa/bin

ARG TARGETARCH
ARG RUSTUP_VERSION=1.29.1
ARG RUSTUP_X86_64_SHA256=331228566cc931f32cd684f9bebc5956a5e5d7394c8d5de595f196a658ab98e6
ARG RUSTUP_AARCH64_SHA256=1ddf36182ac5d1782dbeefcb9bea7f5f9412d88f4a0d5047b1564a223624e8c6

RUN apk add --no-cache --repository=https://mirror.17166969.xyz/current/alpine/v3.24/main --repository=https://mirror.17166969.xyz/current/alpine/v3.24/community \
    binutils=2.45.1-r1 \
    bash=5.3.9-r1 \
    file=5.47-r2 \
    make=4.4.1-r4 \
    musl-dev=1.2.6-r3

# Rust links host proc-macros against -lgcc_s, which only gcc's package symlinks; the C
# compiler and linker driver is the owned clang.
RUN apk add --no-cache --repository=https://mirror.17166969.xyz/current/alpine/v3.24/main --repository=https://mirror.17166969.xyz/current/alpine/v3.24/community libgcc=15.2.0-r5 \
    && ln -s libgcc_s.so.1 /usr/lib/libgcc_s.so \
    && ln -s /opt/laputa/bin/clang /usr/local/bin/cc

RUN case "$TARGETARCH" in \
        amd64) arch=x86_64; sum=$RUSTUP_X86_64_SHA256 ;; \
        arm64) arch=aarch64; sum=$RUSTUP_AARCH64_SHA256 ;; \
        *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac \
    && init=/tmp/rustup-init \
    && wget -q -O "$init" "https://static.rust-lang.org/rustup/archive/${RUSTUP_VERSION}/${arch}-unknown-linux-musl/rustup-init" \
    && echo "$sum  $init" | sha256sum -c - \
    && chmod +x "$init" \
    && "$init" -y --default-toolchain none \
    && rm "$init"

ENV PATH="/root/.cargo/bin:$PATH"

COPY rust-toolchain.toml /tmp/rust-toolchain.toml
RUN channel="$(sed -n 's/^channel *= *"\(.*\)"/\1/p' /tmp/rust-toolchain.toml)" \
    && test -n "$channel" \
    && rustup toolchain install "$channel" \
        --target x86_64-unknown-linux-musl \
        --target aarch64-unknown-linux-musl \
        --component rust-src \
        --component clippy \
    && rustup default "$channel" \
    && rm /tmp/rust-toolchain.toml
