#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
app=$1 saved=$2 work=$3 out=$4
mkdir "$out"
bash "$d/offline.sh" "$app" "$saved" "$work/host" "$out/seed-checked"
ruby "$d/offline_diff.rb" "$out/seed-checked"
report="$out/seed-checked/after.json"
for mode in NO_DELEGATE TEST_INTEGER regular; do
  env "$mode=1" ruby "$d/closed_entries.rb" "$app" "$work/index" "$saved" "$work/host" "$report" "$out/$mode"
done
ruby -rjson -e '
  read=->(m){JSON.parse(File.read("#{ARGV[0]}/#{m}.json"))["changes"]}
  base=read.call("regular")
  raise unless base.size==4 && base.sum { _1["keys"].size }==9
  raise unless read.call("NO_DELEGATE")==base.reject { _1["proof"]["origins"] }
' "$out"
ruby "$d/rescue_inputs.rb" "$app" "$work/index" "$saved" "$out/regular" "$report" "$out/rescue"
ASSUME_ARCHIVES=1 ruby "$d/contract_paths.rb" "$app" "$work/index" "$saved" "$out/rescue" "$out/gems"
ruby "$d/terminal_paths.rb" "$app" "$work/index" "$saved" "$out/rescue" "$out/strict"
FORM_SESSION=1 ruby "$d/terminal_paths.rb" "$app" "$work/index" "$saved" "$out/gems" "$out/form"
for mode in strict form; do
  ruby "$d/return_ledger.rb" "$app" "$work/index" "$saved" "$out/$mode"
  bash "$d/offline.sh" "$app" "$saved" "$out/$mode" "$out/$mode-checked"
  ruby "$d/offline_diff.rb" "$out/$mode-checked"
done
bash "$d/offline.sh" "$app" "$saved" "$out/TEST_INTEGER" "$out/withheld"
ruby "$d/offline_diff.rb" "$out/withheld"
ruby -rjson -e 'x=JSON.parse(File.read(ARGV[0])); raise unless x["lost"].map { _1[1]["line"] }.sort==[83,84]' "$out/withheld/changes.json"
