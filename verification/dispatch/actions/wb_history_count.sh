set -eu
d=$(cd "$(dirname "$0")" && pwd)
p=tmp/check1764/sig/sigfactory
out=$1
prior=$2
mkdir "$out"
files=(authentication/token_lookup.rbs oauth/client_metadata_document.rbs surfguard.rbs oauth/authorization_code.rbs qr_code_link.rbs oauth/refresh_token/rotation.rbs)
for i in "${!files[@]}"; do cp "$p/${files[i]}" "$out/orig$i"; done
restore() {
  for i in "${!files[@]}"; do cp "$out/orig$i" "$p/${files[i]}"; done
}
trap restore EXIT
cp "$prior/cache.rbs" "$p/${files[0]}"
cp "$prior/input/mixed.rbs" "$p/${files[1]}"
sed -i '/def resolve_public_ips:/s/ -> untyped$/ -> ::Array[::String]/' "$p/surfguard.rbs"
cp "$prior/keyword.rbs" "$p/${files[3]}"
bundle exec ruby "$d/wb_history_paths.rb" verification/targets/writebook tmp/wb194/full "$p" "$out/scenario"
for i in 0 1 2 3; do
  cp "$out/scenario.$i.qr" "$p/${files[4]}"
  cp "$out/scenario.$i.rotation" "$p/${files[5]}"
  FULL_TREE=1 bundle exec ruby -r./tmp/c943/sig_count "$d/wb_slots.rb" tmp/wb194/full tmp/count448.json "$out/count$i" "$p"
done
cmp "$prior/count/sigfactory.tsv" "$out/count0/sigfactory.tsv"
