<!--
SPDX-License-Identifier: GPL-3.0-or-later
SPDX-FileCopyrightText: 2026 linic <linic@hotmail.ca>
-->

# gurk-tcz

gurk.tcz: [gurk](https://github.com/boxdot/gurk-rs) 0.11.0, a Signal
client for the terminal, as a Tiny Core 17.x extension (32-bit x86),
compiled for an i486 with [rust-i486](https://github.com/linic/rust-i486)
1.100.1 and packaged with [tcz-kit](https://gitlab.com/linichotmailca/tcz-kit)
(a git submodule in `kit/`).

gurk uses Signal's own protocol code (libsignal, through presage and
libsignal-service-rs). Nothing here reimplements any of it: this is a
build recipe, a few patches so that every crate builds without SSE,
CMOV or 64-bit atomics, and a test.

gurk is an unofficial client. Signal doesn't support third-party
clients, and a change on Signal's servers can break it until gurk is
updated.

Tiny Core's mirror has no gurk.tcz, so the name is the program's
(kit README, naming).

## Status

First build in December 2026, on an x86-64 build machine with 2 cores
(Ubuntu 24.04, Docker 29.9.3):

- `make compile`: gurk 0.11.0 compiles with rust-i486 1.99.1,
  `--locked --offline`, in the image with no network.
- `make check`: the kit's checks pass. The i486 scan finds 1766
  instructions in 26 functions, every one behind a CPU check or
  accepted as the CPUID limit (below). rust-i486's own `check-i486`
  finds the same kinds and nothing else: `cpuid`, SSE and AVX
  registers, and 7 `cmov`, which the scan places in functions compiled
  for AVX2.
- `make qemu-test`, the official Tiny Core 17.1 on QEMU's 486 (96 MB):
  gurk.tcz loads, with no other extension; `--version` and `--help`
  work; the first start creates the encrypted database, tries to link,
  and stops on the missing network with gurk's own error; the same
  passphrase opens the database again, a wrong one doesn't. At most
  15 MB resident (VmHWM) in each start. The same with
  `QEMU_CPU=pentium2`.
- By hand, under `qemu-i386 -cpu 486` (one program on an emulated 486,
  which refuses SSE and `cmov` like the real one) with the network:
  gurk connected to Signal over TLS, through ring's portable code,
  opened the linking WebSocket and printed the QR code. Nobody scanned
  it, so after 90 seconds it stopped with "no provisioning message
  received", the expected end.
- Reproducible: `make` in the unpacked sources archive (no git, no
  downloads but Tiny Core's for QEMU, Docker's cache off) gave the same
  gurk.tcz (md5 ef3bbcb7c5db41b195d3868dd7015761), the same program
  byte for byte, and the same sources archive.

Second build December 2026, on another x86-64
build machine (4 cores, Ubuntu 24.04, Docker 29.10.1): `make fetch`,
`make compile` and `make check` pass, and the scan finds the same 1766
instructions in 26 functions. The program came out the same with 4
jobs and with 2 (md5 959d4719531a824642b6f1309d94d4f4), and gurk.tcz's
md5 is 16991b06adf5476a5dc96beaf5f7a4aa with either kit, b6545ac or
0.1.1; that isn't the md5 above, and why wasn't found (the December 8
gurk.tcz wasn't at hand to compare). `make qemu-test` wasn't run: that
machine couldn't reach Tiny Core's mirror.

On December 20, 2026, with tcz-kit 0.2.0 (`c92d1f3`), on a cloud
machine (4 cores, Ubuntu 24.04, Docker 29.10.1, QEMU 8.2.2): gurk.tcz
is 16991b06adf5476a5dc96beaf5f7a4aa again, the same as with 0.1.1,
and so is the program. `make` passes, the QEMU test included, on
QEMU's 486 (at most 12.4 MB resident in a start). The sources archive
(125 MB), unpacked with no git and built with Docker's cache off, gave
the same gurk.tcz.

Again on December 20, 2026, with tcz-kit 0.2.2 (`fd964a0`), on a
cloud machine (4 cores, Ubuntu 24.04, Docker 29.10.1, QEMU 8.2.2,
REUSE 6.3.0), after this round's commits (licence and headers, links,
`TCZ_CPU`): gurk.tcz is 16991b06adf5476a5dc96beaf5f7a4aa again, since
none of the files they changed goes into it. `make` passes: `make
lint` with `reuse lint`, the scan (the same 1766 instructions in 26
functions, all allowlisted), the QEMU test on the 486 (at most 13.6 MB
resident). `release/0.11.0/` now also holds `gurk-0.11.0-symbols.tar.xz`,
the unstripped gurk the kit keeps when it strips it (9.2 MB).
The sources archive (131 MB), unpacked with no git and built with
Docker's cache off (`make -o lint check`), gave the same gurk.tcz. Its
`make lint` fails there: `reuse lint` also reads the kit's files and
the downloads, which a clone leaves out (the kit's issue).

Not checked:

- **Linking with a phone, sending and receiving.** The first real test
  is scanning the QR code.
- **The terminal UI**, which starts only once linked.
- **A real 486 or Pentium II**: speed, and memory once contacts and
  messages are loaded. QEMU's 486 runs `cpuid`, so the CPUID
  requirement (below) is untested by QEMU.

## What it needs

- **A CPU with the CPUID instruction**: any Pentium or later, or one
  of the late 486 models that have it.
  Several crates ask the CPU what it has before choosing their code,
  and run `cpuid` to ask without first testing that the CPU has it:
  Rust's own `std_detect`, `cpufeatures` (sha1, sha2, spqr) and
  `libcrux-platform` (ML-KEM). On a 486 without CPUID, gurk would stop
  with "Illegal instruction" the first time one of them asks, which
  comes early: linking already hashes and encrypts. The kit's
  decisions.md, section 31, has the details for `std_detect`.
  QEMU's 486 runs `cpuid` anyway, so the QEMU test can't show it.
- No other extension: gurk needs only glibc and libgcc_s, which are in
  Tiny Core's base.
- A place for its data that survives a reboot (below).
- The network, to link and to send or receive anything.

## Using it

```sh
tce-load -i gurk.tcz
gurk
```

The first time, gurk asks for a display name (shown only on this
device), a passphrase for its database, and whether to keep that
passphrase in its config file or ask for it at each start. Then it
prints a QR code in the terminal: on your phone, Signal > Settings >
Linked devices > Link a new device, and scan it. The code measured 49
columns by 25 rows (Unicode half blocks, two rows of the code per line
of text), the whole height of an 80x25 text console; gurk also saves
it as a PNG and prints where.

gurk keeps its keys and messages in `~/.local/share/gurk/` and its
configuration in `~/.config/gurk/gurk.toml`. Tiny Core's home is in
RAM: it comes back after a reboot only through the backup
(`filetool.sh`, mydata.tgz, which loads it all into RAM again) or a
persistent home. A directory on a disk is simpler (`gurk --config
/mnt/sda1/gurk/gurk.toml --data-dir /mnt/sda1/gurk/data`). Without one
of those, you link again after every reboot.
The database is encrypted with the passphrase (SQLCipher). Kept in
the config file, the passphrase is as safe as that file.

## Building

On Debian or Ubuntu, with Docker:

```sh
git clone --recurse-submodules https://gitlab.com/linichotmailca/gurk-tcz.git && cd gurk-tcz
make host-setup   # the kit's tools, plus git and patch (sudo apt-get)
make              # fetch, compile, check, test in QEMU, release/0.11.0/
```

Here, with 2 cores: `make fetch` took 2 minutes the first time (714
crates, 116 MB; the git repositories, 8 MB; protoc), `make compile`
17.5 minutes, `make qemu-test` about 1.5 minutes. The compile isn't
incremental: a change to anything the image gets (an input, a patch,
the scripts) compiles everything again. Docker's cache helps only when
none of it changed.

The steps one at a time, each running the ones before it:

| Command | What it does |
|---|---|
| `make fetch` | Downloads gurk and its git dependencies (`git fetch --depth 1` of one commit each), the crates and protoc, checks each, and lays out `build/inputs/`: everything the compile gets. `tools/fetch.sh` |
| `make compile` | Compiles gurk in the rust-i486 image, with no network: `Dockerfile`, `tools/compile.sh`. |
| `make stage` | Lays out gurk.tcz's files: `/usr/local/bin/gurk`, and in `/usr/local/share/doc/gurk/` gurk's license and `crates.txt`, every crate in the program with its license. |
| `make check` | The kit's checks of the .tcz and its files, and the instruction scan (`test/sse-allowlist.txt`). |
| `make qemu-test` | Boots the official Tiny Core 17.1 on QEMU's 486 with gurk.tcz, and runs `test/run.sh`. `make qemu-test QEMU_CPU=pentium2` for the 560Z's CPU. |
| `make` | All of it, then `release/0.11.0/`: the .tcz, its companion files, and `gurk-0.11.0-src.tar.gz`, the sources it was built from. |

## How it's built

What pins what:

```
config.mk  GURK_COMMIT ──> gurk's files, Cargo.lock among them
                              │
             Cargo.lock ──────┼──> each git dependency, at a commit
                              │      presage, libsignal-service-rs, libsignal,
                              │      SparsePostQuantumRatchet, rusqlite (boxdot's)
                              └──> each crate from crates.io, by sha256
config.mk  PROTOC_SHA256 ──> protoc
config.mk  RUST_IMAGE ─────> the compiler, by the image's digest
```

A git commit id is a hash of the commit, which names the hash of its
tree, which names the hash of each file, so one line in `config.mk`
pins the source the way a crate's sha256 does (decisions.md, 18, for
the crates).

**The git dependencies.** gurk isn't on crates.io, and five of its
dependencies come from git. The kit's `tcz-crates` handles crates.io
only, and the compile has no network. So `tools/fetch.sh` has the
kit's `tcz-git` read the git sources from gurk's `Cargo.lock`, fetch
each at its commit into
`cache/git-0.11.0/` (a bare repository with that commit and none of
its history: 8 MB for all six, gurk included), and hands the image a
tar of each (`git archive`). gurk's patch 0001 then points cargo at
those directories with `[patch]` tables (`libsignal-protocol = { path =
"../libsignal/rust/protocol" }`), so cargo needs neither git nor the
network; patch 0002 is the lock file cargo wrote after that. The image
has no git.

Letting cargo fetch from local mirrors was the first idea; it fails
with shallow ones: cargo fetches into a repository of its own, and git
won't fetch from a shallow repository into one that isn't unless told
`--update-shallow`, which cargo doesn't say. A full mirror of
libsignal would have to go into every sources archive.

**The compile** (`tools/compile.sh`) unpacks every source in
`/home/tc/build/src/`, applies `patches/NAME/` to `src/NAME`, has
`tcz-crates vendor` check and unpack the crates, and runs `cargo build
--release --locked --offline`. The Dockerfile runs it with `RUN
--network=none`, so offline is a fact, not a setting. Every path is the
same on every build, because cargo writes source paths into the
program.

**cargo's settings** (`tools/cargo-config.toml`) turn off the SIMD
code of seven crates (aes, polyval, chacha20, sha1 and sha2 0.11,
httparse) with the cfgs each one documents (`aes_backend="soft"`, ...).
That code ran only on a CPU with SSE2, AES-NI or AVX2, never on the
CPUs this is for; without it, the program is smaller and the scan has
far less to accept. They sit under `[target.i486-unknown-linux-gnu]`
so cargo joins them with the image's own rustflags.

## The patches

Each patch file starts with a commit message saying what and why.

| Patch | Why |
|---|---|
| ring 0001, 0002 | ring's build stops on 32-bit x86 without SSE2, and its assembly needs SSE2. Built like an architecture without assembly, it uses its portable C and Rust. The idea comes from Adélie Linux's ring patch. |
| presage 0001 | reqwest's `rustls` feature brings in aws-lc-rs, whose C and assembly need SSE2. `rustls-no-provider` instead; gurk chooses ring. |
| cmov 0001 | The RustCrypto `cmov` crate (constant-time selection, through ctutils for aes-gcm, aes-gcm-siv, digest and universal-hash) writes the `cmov` instruction on any x86. An i486 and an original Pentium don't have it: its portable code there. |
| heapless 0001 | heapless 0.7 (through postcard) has a lock-free memory pool that needs 64-bit atomics on x86, which i486-unknown-linux-gnu doesn't have. The pool is left out there: nothing in gurk's tree uses it, or it wouldn't compile. Also drops its `#![deny(warnings)]` (below). |
| radium 0001 | radium 0.7 (through bitvec, under ratatui-image's sixel support) decides which atomics a target has from a list of target names, which doesn't know i486. Takes them from cargo instead (`CARGO_CFG_TARGET_HAS_ATOMIC`). |
| gurk 0001 | Adds rustls, to install ring's crypto provider at the start of `main()`; takes the patched crates and every git dependency from the directories next to gurk (`[patch]`). |
| gurk 0002 | `Cargo.lock` as cargo rewrote it after 0001. No crate changed version; aws-lc-rs, aws-lc-sys, quinn and a few helpers are gone. |

Compared with an older build iteration (rust-i586 1.94.0, Pentium II): cmov,
heapless and radium are new, for the i486; the older gurk iteration's presage 0002
and the `rust-version` change are gone, rust-i486 1.100.1 being newer
than 1.95.

A crate patched this way is a path dependency, and cargo doesn't cap
the lints of path dependencies the way it does for crates.io's: a
crate with `#![deny(warnings)]` stops the build on a warning that a
newer rustc adds. heapless 0.7 did, hence the second half of its
patch.

## What the scan accepts

`test/sse-allowlist.txt` has a line for each function, in groups,
each with its reason. In short:

| Code | Instructions | Why it can't run on an i486 |
|---|---|---|
| Rust's `std_detect` | `cpuid` | Runs it without testing for it: **the limit**, see "What it needs". |
| `cpufeatures` (in sha1 0.10, sha2 0.10, spqr), `libcrux-platform` | `cpuid` | The same limit. |
| core's `_xgetbv` | `xgetbv` | Called only when `cpuid` reports XSAVE and OSXSAVE. |
| html5ever's tokenizer | SSE2 | Behind `is_x86_feature_detected!("sse2")`. |
| zune-jpeg (JPEG decoding) | AVX2, `cmov` | Behind `is_x86_feature_detected!("avx2")`. |
| simd-adler32 (PNG's zlib checksums) | SSE2, SSSE3, AVX2 | Each behind `is_x86_feature_detected!`. |
| base64-simd | SSSE3, AVX2, `cmov` | Behind vsimd's detection (`is_x86_feature_detected!`). |
| sha1 0.10, sha2 0.10 | SHA-NI, AVX2, `cmov` | Behind `cpufeatures` ("sha" with "sse2", "ssse3", "sse4.1"; "avx2"). |
| spqr (Signal's ratchet) | PCLMULQDQ | Behind `cpufeatures` ("pclmulqdq"). |

Without `tools/cargo-config.toml`, the scan found 163 functions and
18681 instructions: the aes crate's AES-NI and VAES code, with its
copies inlined in libsignal's functions, made about 120 of them.

## What's in here

```
config.mk                 gurk's commit, the patched crates, protoc, the image
Makefile                  fetch, compile, stage, sse-check; the rest is the kit's
Dockerfile, .dockerignore the compile, in the rust-i486 image
tools/fetch.sh            on the build machine: download, check, build/inputs/
tools/compile.sh          in the image: unpack, patch, vendor, cargo build
tools/cargo-config.toml   cargo's settings: the crates' plain code only
patches/NAME/             patches for the source in src/NAME
info/                     gurk.tcz.info.in, changelog.txt
test/run.sh               the test, inside Tiny Core
test/sse-allowlist.txt    the functions the scan accepts, with why
docs/updating.md          a newer gurk, a newer rust-i486
docs/kit-notes.md         what this package found about the kit
kit/                      tcz-kit (git submodule)
```

## The kit

`kit/` is tcz-kit 0.2.2 (fd964a0), from
https://gitlab.com/linichotmailca/tcz-kit, which `.gitmodules` names:
`git clone --recurse-submodules` or `git submodule update --init`
fetches it from there, once 0.2.2 is pushed there. Until then, use a
local copy of the kit (below).

To build with a copy of the kit that isn't on GitLab, point this clone
at it (the kit's README, "A local copy of the kit"); the commit must be
in that copy:

```sh
git clone -b main gurk-tcz.bundle gurk-tcz
cd gurk-tcz
git config submodule.kit.url "$(cd ../tcz-kit && pwd)"   # this clone only
git -c protocol.file.allow=always submodule update --init
make KIT=../tcz-kit
```

## License

linic's files here are under the GPL-3.0-or-later (linic's choice on
December 20, 2026; they were AGPL-3.0 before, like gurk). Each file
says its licence and copyright in its first lines; the files that
can't carry a comment (the `.info.in` file, the change log,
`.gitignore`, `.gitmodules` and the signing key) are covered by
`REUSE.toml`. The licences' texts are in `LICENSES/`, and `LICENSE`
holds the GPL-3.0's. `make lint` checks all of it with the REUSE tool
(https://reuse.software). tcz-kit, in `kit/`, is its own project,
under the GPL-2.0-or-later, which allows its use with
GPL-3.0-or-later code.

The patches change other projects' files, so each one stays under
the licence of the project it changes, as `REUSE.toml` says: gurk's
and presage's under the AGPL-3.0-only, ring's under Apache-2.0 AND
ISC, cmov's under Apache-2.0 OR MIT, heapless's under MIT OR
Apache-2.0, radium's under MIT.

That covers the packaging, not what it packages: gurk itself, in
gurk.tcz, is under the AGPL-3.0-only, and `crates.txt` in the
extension lists every crate in the program with its license.

## Thanks

gurk (boxdot), presage and libsignal-service-rs (whisperfish),
libsignal and SparsePostQuantumRatchet (Signal), ring (Brian Smith),
the RustCrypto crates, and Adélie Linux, whose ring patch for x86
without SSE2 showed the way.
