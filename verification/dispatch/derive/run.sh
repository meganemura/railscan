set -eu
d=$PWD/verification/dispatch/derive
mkdir -p tmp
log=$(mktemp "$PWD/tmp/derive-log.XXXXXX")
bash "$d/boot.sh" "${1:-}" > "$log"
s=$(head -1 "$log")
echo "$s"
if [ "${1:-}" = callers ]; then
  (cd "$s"; ruby bin/rails runner "$d/../normal/exists.rb")
  (cd "$s"; ruby bin/rails runner "$d/observe.rb")
fi
(cd "$s"; ruby bin/rails runner "$d/paths.rb")
bundle exec ruby -Ilib "$d/render.rb" "$s" > "$s/changes.log"
cat "$s/changes.log"
bundle exec ruby -Ilib "$d/compare.rb" "$s" "$(head -1 "$s/changes.log")"
