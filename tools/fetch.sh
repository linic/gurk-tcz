#!/bin/sh

# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 linic <linic@hotmail.ca>

##################################################################
# Download everything gurk is built from, check it, and lay out
# INPUTS_DIR: what the image that compiles gurk gets (the Dockerfile
# copies it in, and nothing else from the build machine but the
# patches and two scripts). Runs on the build machine, which needs
# git, patch, curl or wget, and sha256sum, but no Rust.
#
#   INPUTS_DIR/git/NAME.tar   a git repository's files at one commit
#   INPUTS_DIR/crates/        the crates.io crates, as .crate files
#   INPUTS_DIR/PROTOC_ZIP     protoc
#   INPUTS_DIR/sources.txt    what each of those is, for compile.sh
#
# What pins what:
#   config.mk's GURK_COMMIT  gurk's files, its Cargo.lock among them
#   that Cargo.lock          each git dependency's commit, and each
#                            crate's sha256
#   config.mk's PROTOC_SHA256  protoc
#
# A git commit id is a hash of the commit, which names the hash of its
# tree, which names the hash of each file, so the id pins the files
# the way a sha256 pins a download. git checks it while it unpacks:
# it computes each object's id from its content.
#
# The downloads are kept, checked again on each run, and fetched only
# when missing:
#   GIT_CACHE/NAME.git   a bare repository holding one commit and none
#                        of its history (git fetch --depth 1): about
#                        9 MB for the six repositories gurk needs
#   CRATES_DIR/NAME-VERSION.crate
#
# The repositories reach the image as tar files (git archive), not as
# repositories: the image has no git, and cargo doesn't fetch them.
# gurk's patch 0001 points cargo at the unpacked directories instead
# ([patch] with paths), so the compile needs nothing from git and
# nothing from the network. The kit's tcz-git lists, fetches and
# archives them (its comment says why cargo isn't left to fetch them
# from local mirrors).
#
# Settings come from the environment (the Makefile passes config.mk's):
#   GURK_REPO GURK_COMMIT  where gurk is, and which commit
#   PATCHED_CRATES         crates.io crates gurk-tcz patches, name@version
#   PROTOC_URL PROTOC_SHA256
#   CRATES_URL             crates.io's file server (the kit's tcz.mk)
#   TCZ_KIT                the kit, for tcz-git, tcz-fetch and tcz-crates
#
# usage: fetch.sh INPUTS_DIR GIT_CACHE CRATES_DIR PROTOC_ZIP
##################################################################

set -eu
PROG='fetch.sh'

die()
{
  echo "$PROG: $*" >&2
  exit 1
}

say()
{
  echo "$PROG: $*"
}

# crate_sha256 CARGO_LOCK NAME VERSION
# The sha256 the lock file gives for that crates.io crate.
crate_sha256()
{
  sha=$(awk -v want_name="$2" -v want_version="$3" '
    function value(line) { sub(/^[^"]*"/, "", line); sub(/".*$/, "", line); return line }
    /^\[/ {
      if (name == want_name && version == want_version && source ~ /^(registry|sparse)\+/) print checksum
      name = version = source = checksum = ""; next
    }
    /^name = /     { name = value($0) }
    /^version = /  { version = value($0) }
    /^source = /   { source = value($0) }
    /^checksum = / { checksum = value($0) }
    END { if (name == want_name && version == want_version && source ~ /^(registry|sparse)\+/) print checksum }
  ' "$1")
  printf '%s\n' "$sha" | grep -qE '^[0-9a-f]{64}$' \
    || die "$1 has no crates.io crate $2 $3: is PATCHED_CRATES up to date?"
  printf '%s\n' "$sha"
}

# put FILE DIR
# A hard link in DIR when the two are on one file system, else a copy.
put()
{
  ln -f "$1" "$2/" 2> /dev/null || cp "$1" "$2/"
}

[ $# -eq 4 ] || die "usage: fetch.sh INPUTS_DIR GIT_CACHE CRATES_DIR PROTOC_ZIP"
inputs=$1
git_cache=$2
crates_dir=$3
protoc_zip=$4
for var in GURK_REPO GURK_COMMIT PATCHED_CRATES PROTOC_URL PROTOC_SHA256 CRATES_URL TCZ_KIT; do
  eval "value=\${$var:-}"
  [ -n "$value" ] || die "$var is not set (the Makefile passes it from config.mk)."
done
for tool in git patch; do
  command -v "$tool" > /dev/null 2>&1 || die "'$tool' is missing. On Debian or Ubuntu: sudo apt-get install $tool"
done

# Everything is written to INPUTS_DIR.part, renamed at the end: a run
# that stops halfway leaves no INPUTS_DIR for make to take as done.
rm -rf "$inputs" "$inputs.part"
mkdir -p "$inputs.part/git" "$inputs.part/crates"
tmp=$inputs.part/tmp
mkdir "$tmp"
sources=$inputs.part/sources.txt
cat > "$sources" <<'EOF'
# What tools/compile.sh unpacks, written by tools/fetch.sh:
#   git NAME COMMIT URL      git/NAME.tar, the repository's files at COMMIT
#   crate NAME VERSION SHA256  crates/NAME-VERSION.crate, patched by patches/NAME/
#   protoc FILE SHA256
EOF

# 1. gurk, at the commit config.mk pins, and the lock file in it.
"$TCZ_KIT/bin/tcz-git" fetch "$GURK_REPO" "$GURK_COMMIT" "$git_cache/gurk.git"
git -C "$git_cache/gurk.git" show "$GURK_COMMIT:Cargo.lock" > "$tmp/upstream.Cargo.lock"

# 2. Each git dependency, at the commit that lock file pins. NAME is
# the URL's last part, without ".git": the directory gurk's patch 0001
# expects the files in (../libsignal).
"$TCZ_KIT/bin/tcz-git" list "$tmp/upstream.Cargo.lock" > "$tmp/git.txt"
while read -r name url commit; do
  "$TCZ_KIT/bin/tcz-git" fetch "$url" "$commit" "$git_cache/$name.git"
done < "$tmp/git.txt"

# Each repository, gurk's first, goes in as a tar file of its files at
# that commit, under NAME/.
{ echo "gurk $GURK_REPO $GURK_COMMIT"; cat "$tmp/git.txt"; } > "$tmp/repositories.txt"
while read -r name url commit; do
  "$TCZ_KIT/bin/tcz-git" archive "$git_cache/$name.git" "$commit" "$name" \
    "$inputs.part/git/$name.tar"
  echo "git $name $commit $url" >> "$sources"
done < "$tmp/repositories.txt"

# 3. The crates. gurk's own lock file names git repositories, which
# tcz-crates can't fetch; after gurk's patches, it names none (the
# git dependencies become paths, ../libsignal), only crates.io. So the
# patches are applied here too, to a copy, just for that lock file:
# the image applies them again to the copy it compiles.
mkdir "$tmp/patched"
tar -xf "$inputs.part/git/gurk.tar" -C "$tmp/patched"
for p in patches/gurk/*.patch; do
  patch --quiet --batch --forward --fuzz=0 --no-backup-if-mismatch \
    -d "$tmp/patched/gurk" -p1 < "$p" || die "$p doesn't apply to gurk $GURK_COMMIT"
done
lock=$tmp/patched/gurk/Cargo.lock
if grep -q '^source = "git' "$lock"; then
  die "after patches/gurk/, $lock still names a git repository: give it a [patch] with a path in 0001, then regenerate 0002"
fi
"$TCZ_KIT/bin/tcz-crates" fetch "$lock" "$CRATES_URL" "$crates_dir"
"$TCZ_KIT/bin/tcz-crates" list "$lock" > "$tmp/crates.txt"
while read -r name version _; do
  put "$crates_dir/$name-$version.crate" "$inputs.part/crates"
done < "$tmp/crates.txt"

# 4. The crates gurk-tcz patches: after patch 0002 they're paths in the
# lock file, so tcz-crates doesn't list them. Their sha256 comes from
# upstream's lock file.
for crate in $PATCHED_CRATES; do
  name=${crate%@*}
  version=${crate#*@}
  sha256=$(crate_sha256 "$tmp/upstream.Cargo.lock" "$name" "$version")
  [ -d "patches/$name" ] || die "PATCHED_CRATES names $name, but there's no patches/$name/"
  "$TCZ_KIT/bin/tcz-fetch" "$CRATES_URL/$name/$name-$version.crate" \
    "$crates_dir/$name-$version.crate" "$sha256" > /dev/null
  put "$crates_dir/$name-$version.crate" "$inputs.part/crates"
  echo "crate $name $version $sha256" >> "$sources"
done

# 5. protoc.
"$TCZ_KIT/bin/tcz-fetch" "$PROTOC_URL" "$protoc_zip" "$PROTOC_SHA256" > /dev/null
put "$protoc_zip" "$inputs.part"
echo "protoc ${protoc_zip##*/} $PROTOC_SHA256" >> "$sources"

rm -rf "$tmp"
mv "$inputs.part" "$inputs"
say "$(grep -c '^git ' "$inputs/sources.txt") git repositories, $(find "$inputs/crates" -name '*.crate' | wc -l) crates and protoc in $inputs"
