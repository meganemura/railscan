set -eu
r=$PWD/tmp
d=$PWD/verification/dispatch/actions
out=$r/${1:?new directory}
mkdir "$out"
ruby "$d/captured_selector_test.rb"
for h in none all_macro_entries; do
  HOLD=$h ruby "$d/captured_selector.rb" "$r/check1764" "$r/chain2223/4.ivar" "$out/$h.json"
  for project in dispatch-product dispatch-keyreq; do
    (cd ../"$project" && bundle exec ruby "$d/capture_compare.rb" "$r/private2200.json" "$r/check1764" "$r/chain2223/4.ivar" "$out/$h.json" "$out/$project-$h.json")
  done
done
ruby -rjson -e '
a,b=ARGV.take(2).map{|p|JSON.parse(File.read(p))[1]}
diff=a.zip(b).select{|x,y|!x["type"] && y["type"]}
raise unless diff.size==4 && diff.all?{|_,y|y["method"]=="verify_presentation!"}
File.write(ARGV.last,JSON.generate(delta:diff))' "$out"/dispatch-{product,keyreq}-none.json "$out/diff.json"
bundle exec ruby "$d/wb_erase_private.rb" tmp/check1764/sig/sigfactory "$out/diff.json" "$out/erased"
bash "$d/wb_recheck_private.sh" "$out/erased" "tmp/$1/cold"
for project in dispatch-product dispatch-keyreq; do
  (cd ../"$project" && bundle exec ruby "$d/wb_private_delta.rb" "$r/private2200.json" "$r/check1764" "$out/cold/scarp.json" "$out/$project-cold.json")
done
