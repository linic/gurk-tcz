# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 linic <linic@hotmail.ca>

# gurk.tcz: gurk, a Signal client for the terminal, compiled for an
# i486, the CPU Tiny Core asks x86 extensions to run on. Three steps
# here, then the kit's (README.md has the whole picture):
#
#   make fetch     download gurk, its git dependencies, its crates and
#                  protoc, each checked, into cache/; lay out what the
#                  compile gets in build/inputs/
#   make compile   compile gurk in the rust-i486 image, with no
#                  network, into build/compile/
#   make stage     lay out gurk.tcz's files in build/stage/
#
# then "make check", "make qemu-test" and "make" (the release), which
# run the steps before them. "make help" lists them all.

include config.mk

KIT ?= kit
ifeq ($(wildcard $(KIT)/tcz.mk),)
$(error $(KIT)/tcz.mk is missing. Fetch the kit: git submodule update --init)
endif
include $(KIT)/tcz.mk

INPUTS  = $(BUILD_DIR)/inputs
COMPILE = $(BUILD_DIR)/compile
GURK    = $(COMPILE)/gurk
PATCHES = $(sort $(wildcard patches/*/*.patch))

.PHONY: fetch compile sse-check

# ---------------------------------------------------------------
# 1. fetch: on the build machine. Again when config.mk, a patch of
# gurk's or the script changes; what's already in cache/ and checks out
# isn't downloaded again.

fetch: $(INPUTS)/sources.txt ## Download and check every source into cache/, lay out build/inputs/

$(INPUTS)/sources.txt: config.mk tools/fetch.sh $(wildcard patches/gurk/*.patch)
	GURK_REPO='$(GURK_REPO)' GURK_COMMIT='$(GURK_COMMIT)' \
	PATCHED_CRATES='$(PATCHED_CRATES)' \
	PROTOC_URL='$(PROTOC_URL)' PROTOC_SHA256='$(PROTOC_SHA256)' \
	CRATES_URL='$(CRATES_URL)' TCZ_KIT='$(TCZ_KIT)' \
	tools/fetch.sh $(INPUTS) $(GIT_CACHE) $(CRATES_DIR) $(CACHE_DIR)/$(PROTOC_ZIP_NAME)

# ---------------------------------------------------------------
# 2. compile: in Docker, in the rust-i486 image (Dockerfile,
# tools/compile.sh, tools/cargo-config.toml). Again when an input, a
# patch or one of those changes.

compile: $(GURK) ## Compile gurk in the rust-i486 image, into build/compile/

$(GURK): $(INPUTS)/sources.txt $(PATCHES) Dockerfile .dockerignore tools/compile.sh \
    tools/cargo-config.toml kit/bin/tcz-crates kit/lib/common.sh
	$(TCZ_KIT)/bin/tcz-docker-export $(COMPILE) . \
	  RUST_IMAGE=$(RUST_IMAGE) JOBS=$(JOBS)

# compile makes these too.
$(COMPILE)/LICENSE-AGPL-3.0 $(COMPILE)/crates.txt $(COMPILE)/build-info.txt: $(GURK)

# ---------------------------------------------------------------
# 3. stage: gurk.tcz's files, laid out like /. The kit strips gurk
# (tcz-normalize).

stage: $(GURK) $(COMPILE)/LICENSE-AGPL-3.0 $(COMPILE)/crates.txt ## Lay out gurk.tcz's files in build/stage/
	rm -rf $(STAGE_DIR)
	install -D -m 755 $(GURK) $(STAGE_DIR)/gurk/usr/local/bin/gurk
	install -D -m 644 $(COMPILE)/LICENSE-AGPL-3.0 $(STAGE_DIR)/gurk/usr/local/share/doc/gurk/LICENSE-AGPL-3.0
	install -D -m 644 $(COMPILE)/crates.txt $(STAGE_DIR)/gurk/usr/local/share/doc/gurk/crates.txt

# ---------------------------------------------------------------
# The instruction scan, as part of make check: every function in gurk
# that holds an instruction an i486 lacks must be in
# test/sse-allowlist.txt, with its reason. It reads the program before
# it's stripped. ($(TCZ_SCAN_SSE) is tcz-scan-sse --cpu $(TCZ_CPU),
# config.mk's i486.)

check: sse-check
sse-check: $(GURK) ## Scan gurk for instructions an i486 lacks
	$(TCZ_SCAN_SSE) $(GURK) test/sse-allowlist.txt
