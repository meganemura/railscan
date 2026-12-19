#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
g=$(realpath "$2")
(
  cd "$g"
  echo '3ab77f0891b218723110f3c2d530c16a4ba855dd550c26d08993e990a16e26ef  typeid-0.2.2.gem
7d61753c2c8eb79f60c60a5afa1a3ef181492d74b11d3067af88898704ddac43  uuid7-0.2.0.gem' | sha256sum -c -
)
lib=$(mktemp -d "$o/gems.XXXXXXXX")
(cd "$lib";gem unpack "$g/typeid-0.2.2.gem";gem unpack "$g/uuid7-0.2.0.gem")
ruby -I"$lib/uuid7-0.2.0/lib" -I"$lib/typeid-0.2.2/lib" "$d/concern_hosts.rb" "$o"
lean --run "$d/ConcernHosts.lean" "$o"
ruby "$d/concern_read.rb" "$o"
for phase in open initialized persisted;do rbs -I "$o/${phase}_projection.rbs" validate;done
sha256sum "$o"/{hosts.json,open_projection.rbs,initialized_projection.rbs,persisted_projection.rbs}
sed '/^def main /,$d' "$d/ConcernHosts.lean" >"$o/ConcernHosts.lean"
(cd "$o";lean -o ConcernHosts.olean ConcernHosts.lean)
LEAN_PATH="$o" lean --run "$d/ConcernCut.lean" "$o"
ruby "$d/concern_cut.rb" "$o"
LEAN_PATH="$o" lean --run "$d/ConcernWrite.lean" "$o"
sed '/^def main /,$d' "$d/ConcernWrite.lean" >"$o/ConcernWrite.lean"
(cd "$o";LEAN_PATH=. lean -o ConcernWrite.olean ConcernWrite.lean)
LEAN_PATH="$o" lean --run "$d/WriterCut.lean" "$o"
ruby "$d/concern_write.rb" "$o"
rbs -I "$o/writable.rbs" validate
sha256sum "$o/writable.rbs"
LEAN_PATH="$o" lean --run "$d/AliasRead.lean" "$o"
