#!/usr/bin/env bash
set -euo pipefail
here=$(realpath "$(dirname "$0")")
mkdir "$2"
export LEAN_PATH="$(realpath "$2"):$(realpath "$1")"
cd "$2"
sed '/^def main/,$d' "$here/Layers.lean" > ScopeLayers.lean
lean -o ScopeLayers.olean ScopeLayers.lean
ruby -rjson > cases.json <<'RUBY'
a={site:"a",context:"one",target:"X#f",arguments:"String",evidence:"proof",checked:true}
b=a.merge(site:"b")
scope={lock:"lock",closure:"inventory",calls:[a,b],complete:true}
updates=[scope,scope.merge(calls:[b,a]),scope.merge(lock:"v2"),scope.merge(closure:"changed"),
 scope.merge(calls:[a]),scope.merge(calls:[a,b,a.merge(site:"c")]),
 *%i[site context target arguments evidence].map{|k|scope.merge(calls:[a.merge(k=>"other"),b])},
 scope.merge(complete:false),scope.merge(calls:[]),scope.merge(calls:[a.merge(checked:false),b]),
 scope.merge(calls:[a,a.merge(arguments:"Integer")]),scope.merge(calls:[a.merge(arguments:" "),b])]
puts JSON.generate(updates)
RUBY
lean --run "$here/CallScope.lean" cases.json | tee proof.log
test "$(tail -2 proof.log | head -1)" = "[true,true,true,true,true,true,true,true,true,true,true,false,false,false,false,false]"
test "$(tail -1 proof.log)" = "[true,true,false,false,false,false,false,false,false,false,false,false,false,false,false,false]"
