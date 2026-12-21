#!/bin/sh

# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 linic <linic@hotmail.ca>

##################################################################
# gurk.tcz's test. Runs inside Tiny Core, as user tc, after the kit's
# guest/run.sh loaded gurk.tcz, on QEMU's 486 unless make was given
# another QEMU_CPU. TCZ_VERSION and the other TCZ_* variables are set.
# Exit status 0 means it passed.
#
# There's no network in the test, and no Signal account to link, so
# it checks what gurk does before it needs either:
#
#   - it runs at all on this CPU: --version and --help;
#   - its first start, with a config file and a passphrase: it
#     creates its Signal database, encrypted (SQLCipher: AES-256,
#     PBKDF2 and HMAC with SHA-512), then tries to link as a new
#     device, which needs Signal's servers, and stops with an error
#     about the network, not a crash;
#   - the database is really encrypted: no SQLite header in it, a
#     second start with the same passphrase opens it (and gets as far
#     as linking again), and one with a wrong passphrase can't.
#
# What it can't check here: TLS, the linking itself (the QR code), and
# the terminal UI, which starts only once linked. README.md says what
# was checked by hand, and how.
##################################################################

set -u
failures=0

# check DESCRIPTION COMMAND...: run a test command, say ok or FAILED.
check()
{
  description=$1
  shift
  if "$@"; then
    echo "ok: $description"
  else
    echo "FAILED: $description"
    failures=$((failures + 1))
  fi
}

work=$HOME/gurk-test
rm -rf "$work"
mkdir -p "$work"

check "gurk is /usr/local/bin/gurk" \
  [ "$(command -v gurk)" = /usr/local/bin/gurk ]
check "gurk --version says 'gurk $TCZ_VERSION'" \
  [ "$(gurk --version)" = "gurk $TCZ_VERSION" ]
help_lists_relink()
{
  gurk --help | grep -q -- '--relink'
}
check "gurk --help lists its options (--relink)" help_lists_relink

# The smallest config gurk accepts: a display name. device_name is
# what the phone would show for this device once linked.
cat > "$work/gurk.toml" <<'EOF'
device_name = "gurk-tcz-test"

[user]
display_name = "gurk-tcz test"
EOF

# run_gurk NAME PASSPHRASE
# Starts gurk with the test's config and data directory, its output in
# $TCZ_ARTIFACTS/NAME.log (copied to build/qemu-artifacts/ after the
# test), and waits for it, reading /proc/PID/status every half second:
# VmHWM there is the most memory the process has had resident so far
# (busybox time -v's "Maximum resident set size" is 4 times too big:
# it takes the kilobytes Linux gives for pages). Writes the exit status to $work/NAME.status, VmHWM's last
# value to NAME.peak-kb and the seconds it ran to NAME.seconds. Stops
# gurk after 10 minutes: it could wait for a network that never comes.
run_gurk()
{
  start=$(date +%s)
  gurk --config "$work/gurk.toml" --data-dir "$work/data" --passphrase "$2" \
    < /dev/null > "$TCZ_ARTIFACTS/$1.log" 2>&1 &
  pid=$!
  peak=0
  halves=0
  # Until it exits: then it's a zombie (State: Z) until "wait" below,
  # and its status has no VmHWM any more.
  while ! grep -q '^State:[[:space:]]*Z' "/proc/$pid/status" 2> /dev/null \
      && [ -e "/proc/$pid" ]; do
    hwm=$(sed -n 's/^VmHWM:[[:space:]]*\([0-9]*\) kB$/\1/p' "/proc/$pid/status" 2> /dev/null)
    [ -z "$hwm" ] || peak=$hwm
    [ "$halves" -lt 1200 ] || kill "$pid"
    usleep 500000
    halves=$((halves + 1))
  done
  wait "$pid"
  echo $? > "$work/$1.status"
  echo "$peak" > "$work/$1.peak-kb"
  echo $(($(date +%s) - start)) > "$work/$1.seconds"
}

# exited_with NAME STATUS: 1 is gurk's own error exit. A crash would be
# 128 and more: 132 for an illegal instruction (SIGILL), 139 for a
# segmentation fault; 143 if run_gurk had to stop it.
exited_with()
{
  [ "$(cat "$work/$1.status")" = "$2" ]
}

# log_has NAME TEXT
log_has()
{
  grep -qF -- "$2" "$TCZ_ARTIFACTS/$1.log"
}

# no_panic NAME: a Rust panic prints "panicked at".
no_panic()
{
  ! grep -q 'panicked at' "$TCZ_ARTIFACTS/$1.log"
}

# 1. The first start.
run_gurk first-start 'gurk-tcz test passphrase'
check "first start: it says it's linking a new device, named in the config" \
  log_has first-start 'Linking new device with device name: gurk-tcz-test'
check "first start: then it stops on the network (offline), with its own error" \
  log_has first-start 'failed to provision device'
check "first start: exit status 1, not a crash" exited_with first-start 1
check "first start: no panic" no_panic first-start
db=$work/data/signal.sqlite
check "first start: it created its Signal database, $db" [ -s "$db" ]

# An SQLite file starts with the 16 bytes "SQLite format 3" and a NUL.
# SQLCipher encrypts the whole file, that header too.
not_plain_sqlite()
{
  [ "$(dd if="$db" bs=15 count=1 2> /dev/null)" != 'SQLite format 3' ]
}
check "the database is encrypted: no SQLite header" not_plain_sqlite

# 2. The same passphrase opens it: gurk gets as far as linking again.
run_gurk second-start 'gurk-tcz test passphrase'
check "second start, same passphrase: it opens the database and tries to link again" \
  log_has second-start 'Linking new device with device name: gurk-tcz-test'
check "second start: exit status 1, not a crash" exited_with second-start 1

# 3. A wrong passphrase doesn't: SQLCipher's HMAC check of the first
# page fails, and gurk says it can't open the database.
run_gurk wrong-passphrase 'not the passphrase'
check "wrong passphrase: gurk can't open the database" \
  log_has wrong-passphrase 'failed to open signal storage'
not_linking()
{
  ! log_has wrong-passphrase 'Linking new device'
}
check "wrong passphrase: and doesn't get to linking" not_linking
check "wrong passphrase: exit status 1, not a crash" exited_with wrong-passphrase 1

# How long each start took and the most memory it used, for the
# test's log. QEMU's speed says little about a real 486 or Pentium
# II's: time it there too.
for run in first-start second-start wrong-passphrase; do
  echo "$run: $(cat "$work/$run.seconds") s, at most $(cat "$work/$run.peak-kb") kB resident (VmHWM)"
done

[ "$failures" -eq 0 ]
