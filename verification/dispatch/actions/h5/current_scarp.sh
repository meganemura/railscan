set -eu
export SCARP_RBS_DIR=$(bundle show rbs)
r=$PWD
for app in h5anon h5typed allbool check1764;do
  for name in baseline after;do
    exe=$r/tmp/baseline
    if test "$name" = after;then exe=$r/target/debug/scarp;fi
    for mode in off on;do
      flags=()
      if test "$mode" = on;then flags=(--with-fixes);fi
      (cd ../dispatch1526/tmp/"$app";"$exe" check --format=json --results --calls "${flags[@]}" --output="$r/tmp/$app-$name-$mode.json") || test $? = 1
    done
  done
  ruby -rjson -e 'ARGV.each_slice(2){|paths|a,b=paths.map{|p|JSON.parse(File.read(p))["files"].select{|f|f["kind"]=="ruby"}.to_h{|f|[f["path"],f]}};p [paths.first,a.size,a.count{|k,f|f!=b[k]},b.values.sum{|f|Array(f["results"]).count{|r|r["chosen_by_untyped"]}}]}' tmp/$app-{baseline,after}-off.json tmp/$app-{baseline,after}-on.json
done
