#!/bin/sh

# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 linic <linic@hotmail.ca>

##################################################################
# Compile gurk for an i486, inside the rust-i486 image (the
# Dockerfile runs this as user tc, with no network). What it gets,
# from tools/fetch.sh on the build machine:
#
#   /home/tc/inputs/sources.txt   the list, with commits and sha256s
#   /home/tc/inputs/git/*.tar     gurk and its git dependencies
#   /home/tc/inputs/crates/       the crates.io crates
#   /home/tc/inputs/protoc-*.zip
#   /home/tc/patches/NAME/        patches for the source in src/NAME
#   /home/tc/kit/bin/tcz-crates   the kit's, with kit/lib/common.sh
#
# And what it leaves in /home/tc/build/out/, which the Dockerfile's
# export stage hands to the build machine:
#
#   gurk                    the program, not stripped (the kit strips
#                           it, after the instruction scan reads its
#                           function names)
#   LICENSE-AGPL-3.0        gurk's license
#   crates.txt              every crate in the program, with its license
#   build-info.txt          the compiler, and what was compiled
#
# Every path is the same on every build: cargo writes the source paths
# into the program (in panic messages), so the same paths give the
# same bytes.
#
# usage: JOBS=N compile.sh
##################################################################

set -eu

inputs=/home/tc/inputs
patches=/home/tc/patches
build=/home/tc/build
src=$build/src
out=$build/out
jobs=${JOBS:-2}

# Tiny Core's busybox has no sha256sum; openssl, which cargo needs
# anyway, has it (the kit's lib/common.sh does the same).
sha256_of()
{
  openssl dgst -sha256 -r "$1" | cut -d ' ' -f 1
}

mkdir -p "$src" "$out"

# 1. Unpack each source sources.txt lists into src/NAME.
while read -r kind name a b; do
  case $kind in
    git)
      # name commit url
      tar -xf "$inputs/git/$name.tar" -C "$src"
      echo "source: $name, git commit $a of $b"
      ;;
    crate)
      # name version sha256: checked again here, like tcz-crates
      # vendor checks the others.
      file=$inputs/crates/$name-$a.crate
      [ "$(sha256_of "$file")" = "$b" ] || { echo "$file: wrong sha256" >&2; exit 1; }
      mkdir "$src/$name"
      tar -xzf "$file" -C "$src/$name" --strip-components=1
      echo "source: $name $a from crates.io, sha256 $b"
      ;;
    protoc)
      # file sha256
      [ "$(sha256_of "$inputs/$name")" = "$a" ] || { echo "$name: wrong sha256" >&2; exit 1; }
      mkdir "$build/protoc"
      unzip -q "$inputs/$name" -d "$build/protoc"
      echo "tool: $name, sha256 $a"
      ;;
    '#'*|'') ;;
    *) echo "sources.txt: unknown line '$kind $name'" >&2; exit 1 ;;
  esac
done < "$inputs/sources.txt"

# The build scripts of presage and libsignal-service look for protoc
# in PROTOC, then on the PATH.
export PROTOC="$build/protoc/bin/protoc"
export PATH="$build/protoc/bin:$PATH"

# 2. Apply each patches/NAME/*.patch to src/NAME, in order. --fuzz=0:
# the context must match exactly, so a patch never lands somewhere
# else than where it was written.
for dir in "$patches"/*/; do
  name=$(basename "$dir")
  [ -d "$src/$name" ] || { echo "patches/$name/: there's no src/$name" >&2; exit 1; }
  for p in "$dir"*.patch; do
    echo "patch: $name/$(basename "$p")"
    patch --quiet --batch --forward --fuzz=0 --no-backup-if-mismatch -d "$src/$name" -p1 < "$p"
  done
done

# 3. The crates.io crates, checked and unpacked where cargo reads them
# instead of crates.io (the kit's tcz-crates, decisions.md 18). The
# lock file is gurk's after patch 0002: every git dependency and every
# patched crate is a path next to gurk, so cargo needs nothing else.
export CARGO_HOME="$build/cargo-home"
/home/tc/kit/bin/tcz-crates vendor "$src/gurk/Cargo.lock" "$inputs/crates" \
  "$build/vendor" "$CARGO_HOME"

# 4. Compile. --locked: stop rather than change the lock file.
# --offline: never look for the network (the image has none anyway).
# No RUSTFLAGS: it would replace the rustflags the image sets for
# targets without 64-bit atomics (/.cargo/config.toml), and ours
# (../.cargo/config.toml, from tools/cargo-config.toml).
cd "$src/gurk"
{
  echo "rustc: $(rustc -vV | tr '\n' ' ')"
  echo "cargo: $(cargo -V)"
  echo "protoc: $("$PROTOC" --version)"
  echo "jobs: $jobs"
  grep -v '^#' "$inputs/sources.txt"
} > "$out/build-info.txt"
cargo build --release --locked --offline --jobs "$jobs"

# 5. The results.
cp target/release/gurk "$out/gurk"
cp LICENSE-AGPL-3.0 "$out/LICENSE-AGPL-3.0"
# Every crate compiled into the program or its build scripts, for
# this target only, with the license each one declares.
# cargo tree marks a crate it already listed with " (*)".
cargo tree --locked --offline --edges normal,build --prefix none \
  --format '{p} {l}' | sed 's/ (\*)$//' | sort -u > "$out/crates.txt"
echo "gurk: $(wc -c < "$out/gurk") bytes, $(wc -l < "$out/crates.txt") crates"
