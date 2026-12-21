# check=skip=InvalidDefaultArgInFrom
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 linic <linic@hotmail.ca>

# Compiles gurk inside the rust-i486 image: Tiny Core 17 (32-bit) with
# a Rust whose rustc targets i486-unknown-linux-gnu. The Makefile runs
# this through the kit's tcz-docker-export, which writes the "export"
# stage's files to build/compile/:
#
#   make compile
#
# Build arguments (the Makefile passes them from config.mk):
#   RUST_IMAGE  the image, pinned by digest
#   JOBS        how many jobs cargo runs at once

# No default: the pin lives in config.mk only. (The first line tells
# Docker not to warn about that.)
ARG RUST_IMAGE
FROM ${RUST_IMAGE} AS compile
ARG JOBS=2

# Only what tools/fetch.sh laid out, the patches, two scripts and
# cargo's settings: the .dockerignore lets nothing else in.
COPY --chown=tc:staff kit/bin/tcz-crates /home/tc/kit/bin/tcz-crates
COPY --chown=tc:staff kit/lib/common.sh /home/tc/kit/lib/common.sh
COPY --chown=tc:staff build/inputs/ /home/tc/inputs/
COPY --chown=tc:staff patches/ /home/tc/patches/
COPY --chown=tc:staff tools/compile.sh /home/tc/tools/compile.sh
COPY --chown=tc:staff tools/cargo-config.toml /home/tc/build/.cargo/config.toml

# --network=none: the compile can use only what was copied in above.
# cargo is told to stay offline too, but this makes it a fact rather
# than a setting.
RUN --network=none JOBS="$JOBS" sh /home/tc/tools/compile.sh

FROM scratch AS export
COPY --from=compile /home/tc/build/out/ /
