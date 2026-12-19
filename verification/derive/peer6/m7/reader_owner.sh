#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$0")
o=$1
ruby "$d/owner_plan.rb" "$o"
ruby "$d/owner_controls.rb" "$o"
lean --run "$d/ReaderOwner.lean" "$o/owners.json"
