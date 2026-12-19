#!/usr/bin/env bash
set -euo pipefail
d=$(cd "$(dirname "$0")" && pwd)
app=$1
saved=$2
full=$3
work=$4
mkdir "$work"
for mode in 00 10 01 11; do
  dest="$work/$mode"
  ruby -rjson -rfileutils -e '
    full,mode,dest=ARGV
    data=JSON.parse(File.read(full+".json"))
    raise unless data["ledger"].size==mode.size
    FileUtils.cp_r(full,dest)
    data["ledger"].each_with_index do |r,i|
      next if mode[i]=="1"
      file=r["path"].delete_prefix("app/controllers/").sub(/\.rb$/, ".rbs")
      orig=File.readlines("#{ARGV[3]}/full/sig/sigfactory/#{file}")
      target="#{dest}/#{file}"
      lines=File.readlines(target)
      select=->(l){l.include?("def #{r["wrapper"]}:")}
      raise unless lines.count(&select)==1 && orig.count(&select)==1
      lines[lines.index(&select)]=orig.find(&select)
      File.write(target,lines.join)
      r["hit"]=false
    end
    File.write(dest+".json",JSON.pretty_generate(data))' "$full" "$mode" "$dest" "$saved"
  run="$dest-run"
  if [[ $mode == 00 ]]; then
    bash "$d/offline.sh" "$app" "$saved" "$dest" "$run"
  else
    mkdir "$run"
    cp "$work/00-run/before.json" "$run/"
    cp -r "$work"/00-run/check.*/{app,sig,Steepfile} "$run/"
    cp -r "$dest/." "$run/sig/sigfactory/"
    rc=0
    (cd "$run"; "$SCARP_EXECUTABLE" check --format=json --calls --results --output=after.json) || rc=$?
    test "$rc" -le 1
  fi
  ruby "$d/offline_diff.rb" "$run"
  ruby "$d/page_audit.rb" "$run" "$dest"
done
ruby "$d/cache_matrix.rb" "$work"
