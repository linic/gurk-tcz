<!--
SPDX-License-Identifier: GPL-3.0-or-later
SPDX-FileCopyrightText: 2026 linic <linic@hotmail.ca>
-->

# What gurk-tcz found about tcz-kit

Made with the kit's old bundle, branch `merged` (b6545ac), in
December 2026. Each note says what happened here and what the kit
could do about it. None stopped the build.

The kit took them up in its next commit after b6545ac ("tcz-git: git
dependencies of a Rust program; notes from gurk-tcz"), which tcz-kit
0.1.1 (e4d8f61, the kit gurk-tcz uses now) holds: `bin/tcz-git` (1,
and tools/fetch.sh now calls it), decisions.md 33 (1) and 31 (6),
writing-a-package.md, section 3 (2 to 5, the rust-i586 line of 7) and
section 5 (8). The second line of 7 no longer applies: the kit is on
GitLab, with one branch. 9 is as the kit already said. The notes
below are as they were written, for the record.

## 1. A Rust program with git dependencies

`tcz-crates list` stops on a package whose source is a git repository,
as its comment says. gurk has five (presage, libsignal-service-rs,
libsignal, SparsePostQuantumRatchet, boxdot's rusqlite), and gurk
itself isn't on crates.io.

What this package does (tools/fetch.sh, tools/compile.sh):

1. Reads the git sources from the lock file:
   `source = "git+URL?tag=...#COMMIT"`, the commit after `#`.
2. Fetches each commit alone into a bare repository in the cache
   (`git init --bare`, `git fetch --depth 1 URL COMMIT`, check
   `FETCH_HEAD^{commit}`), 8 MB for the six here.
3. Hands the image a tar of each (`git archive`), unpacked next to
   gurk.
4. gurk's patch 0001 gives cargo a `[patch."URL"]` table with a path
   for each package the lock file takes from that repository, and 0002
   is the lock file cargo wrote then: no git source left, so
   `tcz-crates` reads it as is, and the image needs neither git nor
   the network.

Two things that didn't work, for the record:

- Letting cargo fetch from local mirrors (`url.X.insteadOf`): with a
  shallow mirror, git refuses to fetch into cargo's own repository
  ("shallow roots are not allowed to be updated") unless given
  `--update-shallow`, which cargo doesn't pass. A full mirror would put
  libsignal's whole history in every sources archive.
- A bare repository made by fetching one commit has no branch, and
  HEAD names `master`: `git clone` of it gives an empty checkout. A
  branch on the commit, and HEAD on that branch, fix it.

A kit tool could take steps 1 to 3 (`tcz-git list LOCK`, `fetch URL
COMMIT REPO`, `archive REPO COMMIT NAME TAR`): fetch.sh's `git_list`
and `git_fetch` were written to move there. Step 4 stays the
package's, because only the package knows the paths.

## 2. A patched crate is a path dependency: no lint cap

writing-a-package.md could say it: cargo caps the lints of crates.io
dependencies, not of path dependencies. A crate patched through
`[patch.crates-io] NAME = { path = ... }` with `#![deny(warnings)]` in
it stops the build on any warning a newer rustc adds. heapless 0.7.17
did, on rustc 1.99.1's `unexpected_cfgs` and `dead_code`; its patch
removes the `deny`.

## 3. More crates for the rust-i486 list

writing-a-package.md, section 3, names portable-atomic, blake3 and
heapless, and says heapless 0.8 can't be fixed with a cfg. Here:

- **heapless 0.7.17** compiled after a small source patch: its pool
  (and the Arc on it), which packs a pointer and a tag in an
  `AtomicU64` on x86, gated on `target_has_atomic = "64"` there.
  heapless 0.8 might take the same patch; not tried.
- **radium 0.7.0** (under bitvec) doesn't compile: its build script
  decides from a list of target names, assumes everything for a target
  it doesn't know, and names `AtomicI64`. Fixed by reading
  `CARGO_CFG_TARGET_HAS_ATOMIC` instead.
- **cmov 0.5.4** (under ctutils, for aes-gcm and digest) compiles,
  but writes `cmov` in inline assembly on any x86, whatever the target
  CPU: SIGILL on an i486 or an original Pentium. The scan flags it, so
  it can't slip through, but a grep before the first build saves a
  compile: `grep -E '^name = "(portable-atomic|blake3|heapless|radium|cmov)"' Cargo.lock`.

## 4. RUN --network=none

The Dockerfile compiles with `RUN --network=none`. `tcz-crates vendor`
already tells cargo to stay offline, but a build script can still open
a connection (some download what they build). With `--network=none`,
offline is a fact. It worked with Docker 29.9.3 and its built-in
Dockerfile frontend (no `# syntax=` line). writing-a-package.md could
suggest it.

## 5. FROM a build argument, without the warning

The compiler's pin lives only in config.mk: the Dockerfile has `ARG
RUST_IMAGE` with no default, then `FROM ${RUST_IMAGE}`, and the
Makefile passes it to `tcz-docker-export`. Docker warns about it
(InvalidDefaultArgInFrom) unless the Dockerfile's first line is
`# check=skip=InvalidDefaultArgInFrom`. A pattern the kit could show,
next to "pinned by its digest in config.mk".

## 6. cpuid without a test, beyond std_detect

decisions.md, section 31, says std_detect runs cpuid without testing
for it. So do `cpufeatures` 0.2 and 0.3 (RustCrypto) and
`libcrux-platform` 0.0.3 (ML-KEM): `cpuid(1)` and `cpuid_count(7, 0)`,
no EFLAGS.ID test, and leaf 7 read without checking that the CPU has
it (an older CPU answers with another leaf's data, Intel says). Their
checks also want leaf-1 bits (SSE2, SSSE3, FMA, ...), which a 486 or
a Pentium II doesn't set, so the leaf-7 answer can't turn a feature
on there. The CPUID requirement is the same as std_detect's.

## 7. Docs

- writing-a-package.md, section 3, still gives rust-i586's image as
  `linichotmailca/rust-i586:1.97.0`; 1.100.1 is published.
- The bundle has two branches: `merged` (HEAD, b6545ac) and `main`
  (da79deb), 9 commits behind it. `main` is an ancestor of `merged`;
  a fast-forward would make it current.

## 8. busybox time -v's memory is 4 times too big

Tiny Core 17.1's busybox (1.36.1) `time -v` reports "Maximum resident
set size (kbytes)" 4 times too big: for `dd bs=16M count=1`, which
fills a 16 MB buffer, it said 72944 kB, in QEMU. It seems to take
`ru_maxrss`, which Linux gives in kilobytes, for a number of 4 KB
pages. gurk's first start showed 62000 kB that way, and 14908 kB as
`VmHWM` in `/proc/PID/status`, which test/run.sh now reads instead
(every half second while gurk runs). Worth a line in
writing-a-package.md, section 5, next to "memory use".

## 9. Size of the sources archive

714 crates, 116 MB, because the lock file lists the crates of every
platform gurk supports (windows-sys, ...), which the kit already says.
With the git repositories and protoc, the sources archive is about
130 MB.
