<!--
SPDX-License-Identifier: GPL-3.0-or-later
SPDX-FileCopyrightText: 2026 linic <linic@hotmail.ca>
-->

# Moving to a newer gurk, rust-i486 or tcz-kit

## A new rust-i486

1. Pull the image and read its digest:

   ```sh
   docker pull linichotmailca/rust-i486:NEW
   docker image inspect linichotmailca/rust-i486:NEW --format '{{json .RepoDigests}}'
   ```

2. Put both in `config.mk`'s `RUST_IMAGE`, add a line to
   `info/changelog.txt` (`2027/01/15 Rebuilt with rust-i486 NEW,
   0.11.0`: the line ends with gurk's version, which doesn't change),
   and run `make`.

3. The scan's allowlist names functions with their hash replaced by
   `*`, so it usually survives a new compiler. If the scan stops on a
   new name, read that function's code before you add a line
   (test/sse-allowlist.txt says what each line accepts).

4. Check whether the image's `/.cargo/config.toml` changed: it sets
   cfgs for crates that need help on a target without 64-bit atomics,
   and a crate it now handles may not need its patch here any more.

## A new gurk

Every patch may need work, so this is done by hand, in a directory of
your own (here `~/gurk-work`, outside the repository).

1. Find the commit of the new tag, and check that it's the one the tag
   names on GitHub:

   ```sh
   git ls-remote https://github.com/boxdot/gurk-rs 'refs/tags/v0.12.0^{}'
   ```

2. Get gurk at that commit, and read its `Cargo.lock` for what
   changed: the git dependencies (`grep 'source = "git' Cargo.lock`),
   and the crates the patches touch:

   ```sh
   git clone https://github.com/boxdot/gurk-rs ~/gurk-work/gurk
   cd ~/gurk-work/gurk && git checkout COMMIT
   grep -E -A1 '^name = "(ring|cmov|heapless|radium|presage|aws-lc-rs)"' Cargo.lock
   ```

   - A crate that changed version: get the new one from crates.io
     (`https://static.crates.io/crates/NAME/NAME-VERSION.crate`),
     unpack it in `~/gurk-work/NAME`, `git init` it, commit it as is,
     then `git am` the old patches from `patches/NAME/`. When one
     doesn't apply, redo it by hand (its message says what it does
     and why), commit, and `git format-patch` the commits back into
     `patches/NAME/`. Change its version in `PATCHED_CRATES`.
   - A crate that's gone from the lock file: drop its patch, its
     `[patch.crates-io]` line in gurk's patch 0001, and its entry in
     `PATCHED_CRATES`.
   - A git dependency at a new commit: clone it in `~/gurk-work/NAME`
     at that commit (NAME as the kit's `tcz-git` names it: the URL's
     last part, without `.git`). presage has a patch; the others are only
     [patch]ed to a path. A new one needs a `[patch."URL"]` table in
     gurk's patch 0001, with a line for each of its packages the lock
     file names.

3. Before compiling, look for what doesn't build without SSE2, CMOV or
   64-bit atomics (writing-a-package.md in the kit, section 3, has the
   list for rust-i486):

   ```sh
   grep -E '^name = "(portable-atomic|blake3|heapless|radium|cmov|ring|aws-lc-rs|aws-lc-sys)"' Cargo.lock
   ```

   Once the crates are unpacked (`make fetch` puts them in
   `cache/crates-VERSION/`), `grep -rn 'AtomicU64\|AtomicI64'` in them
   finds the ones that use 64-bit atomics without asking whether the
   target has them.

4. gurk's patch 0001, by hand: the `rustls` line, the line in `main()`,
   and the `[patch]` tables (the old patch shows all three). Commit it.

5. gurk's patch 0002 is `Cargo.lock` after 0001, written by cargo. With
   everything side by side in `~/gurk-work` (gurk, presage, ring, ...,
   libsignal, SparsePostQuantumRatchet, each patched), let cargo
   rewrite the lock file, in the rust-i486 image (it needs the network,
   for crates.io's index). `--user` lets it write in your directory,
   and CARGO_HOME gives it somewhere writable for that index. Mount
   the directory outside /home/tc, which only tc can enter:

   ```sh
   docker run --rm --user "$(id -u):$(id -g)" \
     -e CARGO_HOME=/work/.cargo-home \
     -v ~/gurk-work:/work -w /work/gurk \
     linichotmailca/rust-i486:1.100.1 cargo metadata --format-version 1 > /dev/null
   ```

   (Checked with a small project, offline: the lock file came out
   owned by the user. Not run on gurk this way: here its 0002 was
   written by a cargo 1.97 on the build machine.)

   Then check that it only removed packages and changed sources: no
   crate should change version (`git diff Cargo.lock`), and no
   `source = "git` line may be left (`tools/fetch.sh` stops if one is).
   Commit, and `git format-patch -2` both into `patches/gurk/`.

6. In `config.mk`: `GURK_VERSION`, `GURK_COMMIT`. In
   `info/changelog.txt`: a line ending with the version. Then `make`.
   The test's expectations (test/run.sh) come from gurk's messages
   ("Linking new device with device name: ...", "failed to provision
   device"): if gurk words them differently, the test says which one
   it didn't find.

## A new tcz-kit

The kit is a submodule from https://gitlab.com/linichotmailca/tcz-kit
(`.gitmodules`). Moving to a newer one is a commit of its own (the
kit's README, "Using it from a package repository"):

```sh
git -C kit fetch origin && git -C kit log --oneline HEAD..origin/main
git -C kit checkout origin/main
git add kit && git commit -m "Update tcz-kit"
```

Read what changed in between first, in the kit's `bin/`, `tcz.mk`,
`lib/` and `guest/`: this package calls `tcz-git`, `tcz-crates`,
`tcz-fetch`, `tcz-docker-export` and `tcz-scan-sse` itself, and the
Dockerfile copies `bin/tcz-crates` and `lib/common.sh`
(`.dockerignore`). A scan that flags new instructions needs the same
care as a new compiler (above, step 3). Then `make`.
