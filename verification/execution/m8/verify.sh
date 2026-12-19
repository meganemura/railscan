# Repeat synthetic tests and the Lean checks without the source snapshots.
set -euo pipefail
out=$(mktemp -d)
cp -R src lean models patches *.rb *.lean *.sh *.json *.tsv *.psv HEAD "$out/"
cd "$out"
cp ledger.tsv expected.tsv
# The frozen input to the second pass consists only of per-rule counts.
cut -f1-15 ledger.tsv > counted.tsv
mv counted.tsv ledger.tsv
sed -i '/^%w\[lb wb\].each do |app|$/,/^end$/d' flow.rb
sed -i '/^ruby ledger.rb$/d; /^ruby risks.rb$/d; /^ruby delta.rb/d' run.sh
bash run.sh
cmp expected.tsv ledger.tsv
echo "Synthetic replay completed in $out"
