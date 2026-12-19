#!/usr/bin/env bash
set -euo pipefail
d=$(realpath "$(dirname "$0")")
core=$(realpath "$1")
tx=$(realpath "$2")
diff=$(realpath "$3")
app=$(realpath "$4")
mkdir "$5"
cd "$5"
export LEAN_PATH=$PWD
echo "e826ff7d33a3939d1144b0cca27f9f7e7042c5044e883f4b191464866d69eb28  $diff" | sha256sum -c -
cp "$core"/{SourceExits,Body,Terminal,Translation}.lean "$tx"/{inventory,lower}.rb "$d"/{TokenCache,GuardSite,CacheGuard}.lean .
patch -p3 Body.lean < <(sed -n '/^diff .*\/Body.lean /,/^diff .*\/CheckDefined.lean /p' "$diff")
patch -p3 lower.rb < <(sed -n '/^diff .*\/lower.rb /,/^diff .*\/symbolic.rb /p' "$diff")
sed -n '/^diff .*\/DefinedField.lean /,/^diff .*\/Rules.md /p' "$diff" | grep '^+' | tail -n+2 | cut -c2- > DefinedField.lean
sha256sum -c <<'HASH'
efadf58132b81309c9539775d9b6b4bce1d015a7a0ec124bbbcdd71ba41ea440  Body.lean
824f5f00260be60768f196fc399c0d0c4d25b045e041b3f8f337c3e88cefe704  DefinedField.lean
e1e4629823bec60d483cd1749c0f36660b57b6b69ceb8f73756e23bf836507de  lower.rb
HASH
for i in SourceExits Body Terminal Translation DefinedField TokenCache GuardSite; do
  lean -o "$i.olean" "$i.lean"
done
ruby -r./lower -rdigest -rjson - "$app" <<'RUBY'
src=File.binread("#{ARGV.first}/app/controllers/concerns/authentication/token_lookup.rb")
sha=Digest::SHA256.hexdigest(src)
raise unless sha=="49126ec788f436f6dc1939bab2d4787e0eb0f5ed8d691296c018ba08e837d250"
pairs=[]
Inventory.walk(Prism.parse(src).value) do |d,o,s|
  next unless d.name==:find_access_token_by_header
  raise unless !s && o=="Authentication::TokenLookup" && !d.parameters
  ir=Lower.new(sha).expr(d.body)
  rhs=ir.dig(:node,:xs,0,:node,:xs,2,:node,:xs,0,:node,:xs,0)
  pairs<<[ir,rhs]
  [0,1,2].each do |i|
    j=-1
    bad=JSON.generate(ir).gsub("@access_token_by_header"){|k| (j+=1)==i ? "@other" : k}
    pairs<<[JSON.parse(bad),rhs]
  end
end
File.write("pairs.json",JSON.generate(pairs))
RUBY
lean --run CacheGuard.lean pairs.json | tee result
test "$(tail -1 result)" = '[true,false,false,false]'
if grep -q sorryAx result; then exit 1; fi
