# Sensitivity, not a general override of an AR reader. Run on disposable scratch.
set -eu
d=$PWD/verification/dispatch/actions
r=$PWD/tmp
p=$r/check1764
name=${1:?new folder}
out=$r/$name
mkdir "$out"
cp -r "$r/chain2213/3.tree" "$out/tree"
file=active_storage/variant_record.rbs
mkdir -p "$out/tree/active_storage"
ruby - "$p/sig/sigfactory/$file" "$out/tree/$file" <<'RUBY'
s=File.read(ARGV[0])
raise unless s.scan(/^  def blob: \(\) -> ::ActiveStorage::Blob$/).size==1
File.write(ARGV[1],s.sub(/^  def blob: \(\) -> ::ActiveStorage::Blob$/){|l|l+"?"})
RUBY
bash "$d/wb_recheck_private.sh" "$out/tree" "tmp/$name/check"
(cd ../dispatch-product && bundle exec ruby "$d/wb_private_delta.rb" "$r/private2200.json" "$p" "$out/check/scarp.json" "$out/result.json") >"$out/log"
sed 's/owning_books_of: ((::ActiveStorage::Blob) blob)/owning_books_of: (untyped blob)/' "$r/chain2213/3.tree/active_storage_authorization.rbs" > "$out/tree/active_storage_authorization.rbs"
bash "$d/wb_recheck_private.sh" "$out/tree" "tmp/$name/reset"
(cd ../dispatch-product && bundle exec ruby "$d/wb_private_delta.rb" "$r/private2200.json" "$p" "$out/reset/scarp.json" "$out/recomputed.json") >"$out/reset.log"
ruby -rjson - "$r/chain2213/4.json" "$out/result.json" "$out/recomputed.json" <<'RUBY'
a,held,b=ARGV.map{|path|JSON.parse(File.read(path))["delta"].map(&:last).select{|x|x["type"]}.to_h{|x|[x.values_at("owner","method","parameter"),x["type"]]}}
k=["::ActiveStorageAuthorization","owning_books_of","blob"]
raise unless held==a.except(k)
raise unless a.size==34 && a.except(k)==b.except(k) && a[k]=="::ActiveStorage::Blob" && b[k]=="::ActiveStorage::Blob | nil"
p [a.size,b.size,a[k],b[k]]
RUBY
