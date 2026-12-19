#!/usr/bin/env bash
set -euo pipefail
app=$1 saved=$2 overlay=$3 run=$4
mkdir "$run"
cp -r "$saved/full/sig" "$run/"
ruby -rjson -rdigest -rfileutils - "$app" "$saved" "$run" <<'RUBY'
app,saved,run=ARGV
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
paths=facts.dig("inputs","files").select { |p,_| p.end_with?(".rb") }
paths.each do |p,sha|
  raise p if p.start_with?("/") || p.split("/").include?("..")
  next if p=="config/sigfactory.rb" && !File.exist?("#{app}/#{p}")
  raise p unless Digest::SHA256.file("#{app}/#{p}").hexdigest==sha
  FileUtils.mkdir_p(File.dirname("#{run}/#{p}"))
  FileUtils.cp("#{app}/#{p}","#{run}/#{p}")
end
paths.delete_if { |p,_| !File.file?("#{run}/#{p}") }
libs=facts.dig("libraries","loaded")
File.write("#{run}/Steepfile","target :probe do\n  library #{libs.map(&:inspect).join(", ")}\n  signature \"sig\"\n  check #{paths.keys.map(&:inspect).join(", ")}\nend\n")
File.write("#{run}/sources.json",JSON.generate(paths))
RUBY
for view in before after; do
  if [[ $view == after ]]; then cp -r "$overlay/." "$run/sig/sigfactory/"; fi
  status=0
  (cd "$run"; "$SCARP_EXECUTABLE" check --format=json --calls --results --output="$view.json") || status=$?
  test "$status" -le 1
done
