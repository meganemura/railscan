set -euo pipefail
here=$(realpath "$(dirname "$0")")
bash "$here/text.sh" "$@"
export LEAN_PATH=$(realpath "$5")
cd "$5"
lean -R "$here" -o Text.olean "$here/Text.lean"
ruby "$here/text_lb.rb" rows.json s4.tsv lines.json all > lb.json
STORE_INPUT=lb.json lean "$here/Store.lean" | tee store-lb.log
STORE_INPUT=writes.json lean "$here/Store.lean" | tee store-wb.log
grep -Fx '[561,566,578,580,581,583,600,604]' store-lb.log
grep -Fx '[11,18,134,181,190,206,210,211,328,642,791,887,888,920,936,937,939]' store-wb.log
