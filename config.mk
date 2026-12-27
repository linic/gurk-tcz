# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 linic <linic@hotmail.ca>

# Everything that changes from one release to the next. The Makefile
# includes this file before the kit's tcz.mk.

# gurk, a Signal client for the terminal: https://github.com/boxdot/gurk-rs
# The extension is gurk.tcz. Tiny Core's mirror has no gurk.tcz.
NAME = gurk
GURK_VERSION = 0.11.0
VERSION = $(GURK_VERSION)

# gurk isn't on crates.io (it depends on git repositories, which
# crates.io refuses), so it comes from git, at the commit its tag
# v0.11.0 names. A git commit id is a hash of the commit, which names
# the hash of its tree, which names the hash of every file: this one
# line pins gurk's source. Check it with
#   git ls-remote https://github.com/boxdot/gurk-rs 'refs/tags/v0.11.0^{}'
GURK_REPO = https://github.com/boxdot/gurk-rs
GURK_COMMIT = 2530ba12c7cc97b1c5c141f5fbabe2d61693abd1

# That commit's Cargo.lock pins the rest, which tools/fetch.sh reads
# from it rather than from this file:
# - every git dependency, at a commit (presage, libsignal-service-rs,
#   libsignal, SparsePostQuantumRatchet, boxdot's rusqlite);
# - every crate from crates.io, by sha256.
#
# The crates.io crates gurk-tcz patches (patches/<name>/), as cargo
# names them (name@version). Their sha256 comes from that lock file
# too. Each patch's message says why it's needed on an i486.
PATCHED_CRATES = ring@0.17.14 cmov@0.5.4 heapless@0.7.17 radium@0.7.0

# protoc, which the build scripts of presage and libsignal-service
# run to turn Signal's .proto files into Rust. It runs on the build
# machine only, inside the image, and isn't in the extension.
# Upstream's 32-bit Linux build; until a protoc.tcz recent enough is on
# a mirror (Tiny Core 17.x's protobuf.tcz is 3.5.1). The sha256 was
# computed from the download: compare it with the one GitHub's release
# page shows next to the file.
PROTOC_VERSION = 36.2
PROTOC_ZIP_NAME = protoc-$(PROTOC_VERSION)-linux-x86_32.zip
PROTOC_URL = https://github.com/protocolbuffers/protobuf/releases/download/v$(PROTOC_VERSION)/$(PROTOC_ZIP_NAME)
PROTOC_SHA256 = 81eb44f4003ddd0626cb847e43a34350d73df23cd2fa9233adb5466ce8dd34a0

# The compiler: rust-i486 (https://github.com/linic/rust-i486), whose
# rustc targets i486-unknown-linux-gnu, as its Docker image on Tiny
# Core 17. Pinned by digest: a republished 1.100.1 would have another.
RUST_IMAGE = linichotmailca/rust-i486:1.100.1@sha256:97bc8fb6e62de844c404f7368d873dbae4064d34aa1ef11af0a0f81cc255421b

# How many jobs cargo runs at once.
JOBS ?= $(shell nproc 2>/dev/null || echo 2)

# The downloads the sources archive holds (make sources), besides the
# package's own files and the kit: gurk and its git dependencies (bare
# repositories, one commit each), the crates, protoc.
GIT_CACHE = $(CACHE_DIR)/git-$(GURK_VERSION)
CRATES_DIR = $(CACHE_DIR)/crates-$(GURK_VERSION)
SOURCE_FILES = $(GIT_CACHE) $(CRATES_DIR) $(CACHE_DIR)/$(PROTOC_ZIP_NAME)

# The oldest CPU gurk is checked for: the i486, Tiny Core's rule for
# x86 extensions (it also needs CPUID: README.md, "What it needs").
# Said once, here, for both checks (tcz-kit 0.2.2's TCZ_CPU): the QEMU
# test boots QEMU's 486, and $(TCZ_SCAN_SSE) in the Makefile scans for
# an i486. The kit's default too; said here so the package's promise
# doesn't move with the kit's. make qemu-test QEMU_CPU=pentium2 still
# boots the 560Z's CPU for one run.
TCZ_CPU = i486

# The kit strips gurk itself (tcz-normalize) and keeps the unstripped
# copy for the release's gurk-VERSION-symbols.tar.xz, so no SYMBOLS:
# that setting is for a package that strips its own programs.

# tools/fetch.sh runs git, and patch to read patches/gurk/0002.
HOST_PACKAGES = git patch

LINT_FILES = tools/fetch.sh tools/compile.sh test/run.sh

# "make publish": the package's GitLab project, and the public part of
# the key that signs the release's SHA256SUMS (gpg --export --armor):
# linic's release key, ed25519 94F088788DDCF62B42051F555A047790CC06309F,
# the same linic.asc as the Docker repositories'.
PROJECT_URL = https://gitlab.com/linichotmailca/gurk-tcz
GITHUB_URL = https://github.com/linic/gurk-tcz
SIGNING_KEY = linic.asc
