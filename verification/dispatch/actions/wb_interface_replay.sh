#!/usr/bin/env bash
set -euo pipefail
d=$(dirname "$(realpath "$0")")
base=$1
audit=$2
out=$3
scarp=$(realpath "$4")
app=$5
# The private probe uses read-only-by-convention hardlinks to the frozen sig
# files. Never edit the linked files. Supply the conflict as an extra library.
ruby "$d/wb_interface_probe.rb" "$base" "$audit" "$out"
export SCARP_RBS_DIR=$(bundle show rbs)
cp "$out/Steepfile" "$out/Steepfile.original"
trap 'cp "$out/Steepfile.original" "$out/Steepfile"' EXIT
for mode in probe override;do
  steep=steep
  if [[ $mode == override ]];then
    cp "$out/Steepfile.shadow" "$out/Steepfile"
    steep=steep-override
  fi
  (cd "$out" && "$scarp" check --format=json --calls --results --output="$mode.json") || test $? = 1
  bundle exec ruby -rsigfactory -rjson -e '
    path,name=ARGV
    project=Sigfactory::Project.new(path)
    rows=project.call_files(["sample.rb"])
    File.write(path+"/"+name+".json",JSON.generate(files:rows))' "$out" "$steep"
done
ruby "$d/wb_interface_check.rb" "$out" "$app" "$out/join.json"
