# Frozen checker inputs only. Run sequentially on the isolated scratch tree.
set -eu
d=$PWD/verification/dispatch/actions
p=tmp/check1764/sig/sigfactory
dest=tmp/${1:?fresh directory}
mkdir "$dest"
for i in cold reader; do
  t=$dest/$i
  mkdir -p "$t/authentication"
  sed -E 's/(def read_request\?: .+ -> ).*$/\1untyped/' "$p/authentication.rbs" >"$t/authentication.rbs"
  sed -E 's/(def bearer_token: .+ -> ).*$/\1untyped/' "$p/authentication/token_lookup.rbs" >"$t/authentication/token_lookup.rbs"
  if test "$i" = reader; then
    mkdir -p "$t/action_dispatch" "$t/rack/request"
    sed -E 's/^  def authorization: .*$/  def authorization: () -> ::String?/' "$p/action_dispatch/request.rbs" >"$t/action_dispatch/request.rbs"
    sed -E 's/^  def (get|head)\?: .*$/  def \1?: () -> bool/' "$p/rack/request/helpers.rbs" >"$t/rack/request/helpers.rbs"
  fi
  bash "$d/wb_recheck_private.sh" "$t" "$t.check"
done
ruby "$d/lb_check_tail.rb" "$dest/cold.check/scarp.json" "$dest/reader.check/scarp.json"
