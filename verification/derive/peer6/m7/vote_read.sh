#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
mkdir -p "$o/reads"
parent=$o
o=$parent/reads
export LEAN_PATH="$o:$parent"
sed '/^def main /,$d' "$d/VoteIdentity.lean" >"$o/VoteIdentity.lean"
lean -o "$o/VoteIdentity.olean" "$o/VoteIdentity.lean"
lean --run "$d/VoteRead.lean" "$o"
ruby "$d/vote_read.rb" "$o"
for name in known maybe unbounded changed;do rbs -I "$o/$name.rbs" validate;done
sha256sum "$o"/{known,maybe,unbounded,changed}.rbs "$o/reads.json"
sed '/^def main /,$d' "$d/VoteRead.lean" > "$o/VoteRead.lean"
lean -o "$o/VoteRead.olean" "$o/VoteRead.lean"
ruby "$d/vote_writes.rb" "$o"
sha256sum "$o/write_flags.json"
