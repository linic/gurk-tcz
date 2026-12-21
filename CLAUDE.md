<!--
SPDX-License-Identifier: GPL-3.0-or-later
SPDX-FileCopyrightText: 2026 linic <linic@hotmail.ca>
-->

# CLAUDE.md

Notes for working on this repository (for Claude and for humans).

## What this is

gurk-tcz makes gurk.tcz, gurk (a Signal client for the terminal)
compiled for an i486 with rust-i486, with tcz-kit as a git submodule
in kit/. Read README.md, then the kit's README.md and
docs/writing-a-package.md (section 3, Rust).

## Conventions (the kit's, see kit/CLAUDE.md)

- config.mk holds every version, commit, hash and pin; scripts take
  them as arguments or from the environment the Makefile sets, and
  never hard-code them.
- POSIX sh, `set -eu`, a comment block at the top of each script
  saying what it does, why, where it runs and what it needs.
  tools/compile.sh runs under Tiny Core's busybox (no sha256sum: it
  uses openssl). `make lint` must pass.
- Downloads go to cache/, generated files to build/, results to
  release/. Nothing a build does edits a tracked file.
- One pin per source: gurk's commit in config.mk; everything else
  follows from gurk's Cargo.lock (tools/fetch.sh). Don't add a hash to
  config.mk that the lock file already holds.
- Patches are `git format-patch` output, one directory per source
  (patches/NAME/ applies to src/NAME/ in the image), with a commit
  message that says what and why. Comments a patch adds start with
  "gurk-tcz:".
- No "i586" in any name. The repository is gurk-tcz, the extension
  gurk.tcz.

## Things that are easy to break

- gurk's patch 0002 (Cargo.lock) must name no git source: the image
  has no git and no network. tools/fetch.sh stops if it does. A new
  git dependency needs a `[patch."URL"]` table in 0001. The git
  dependencies are listed, fetched and archived by the kit's tcz-git
  (moved there from tools/fetch.sh).
- The directories the `[patch]` paths name (../libsignal,
  ../SparsePostQuantumRatchet, ...) are the last part of each git URL,
  without .git: tcz-git names them that way.
- Patched crates.io crates are path dependencies: cargo doesn't cap
  their lints, so a `#![deny(warnings)]` in one stops the build when a
  newer rustc warns (heapless 0.7 did).
- No RUSTFLAGS anywhere: it replaces both the image's rustflags
  (/.cargo/config.toml) and tools/cargo-config.toml's. Add cfgs to
  tools/cargo-config.toml, under [target.i486-unknown-linux-gnu].
- Every path in the image is fixed (/home/tc/build/src, /vendor,
  /cargo-home): cargo writes them into the program.
- patch runs with --fuzz=0, on the build machine (for the lock file)
  and in the image: a patch must apply exactly.
- The QEMU test has no network. gurk's offline first start ends with
  "failed to provision device" and exit status 1; the test relies on
  that wording and on "Linking new device with device name:".
- QEMU's 486 runs cpuid; a real early 486 doesn't have it. gurk needs
  CPUID (std_detect, cpufeatures, libcrux-platform), which only the
  scan's allowlist records.
- Don't name a crate in the allowlist with a pattern wider than its
  function family, and say in each line why the code can't run on an
  i486 (or that it's a limit).
