set -eu
export SCARP_RBS_DIR=$(bundle show rbs)
for app in h5site allbool check1764;do
  for build in sc1755 h5rust;do
    out="$PWD/tmp/h5-$app-$build.json"
    (cd tmp/"$app" && ../"$build"/target/debug/scarp check --calls --results --format=json --output="$out") || test $? = 1
  done
  ruby -rjson - tmp/h5-"$app"-{sc1755,h5rust}.json <<'RB'
a,b=ARGV.map{|path|JSON.parse(File.read(path)).fetch("files").select{|f|f["kind"]=="ruby"}.to_h{|f|[f["path"],f]}}
raise unless a.keys.sort==b.keys.sort
p [ARGV.first,a.size,a.count{|k,f|f!=b[k]}]
%w[results assignments calls diagnostics].each do |key|
  before,after=[a,b].map{|fs|fs.flat_map{|name,f|f.fetch(key).map{|row|[name,row]}}}
  p [key,before.size,after.size,(after-before).size]
  p (after-before).first(4) if a.size==1
end
RB
done
