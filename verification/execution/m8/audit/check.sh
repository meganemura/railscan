set -euo pipefail
cd "$(dirname "$0")"
export LEAN_PATH=..:../lean
(cd ..;export LEAN_PATH=lean:.;for f in SourceExits Body;do lean -o lean/$f.olean lean/$f.lean;done;lean -o Audit.olean Audit.lean)
for d in h14 combined h14b candidate;do
  bash run "$d" test/assigned_test.rb
  ruby -I"$d/lib" probes.rb
done
bash run h14b test/plain_project_test.rb -n /allocate/
for d in main combined h14b candidate; do
  bash run "$d" ../boundary.rb
done
bash run h14b ../handle.rb
for d in main candidate;do
  ruby -I"$d/lib" halt.rb
  ruby -I"$d/lib" selectors.rb
  bash run "$d" ../literal.rb
done
ruby -Imain/lib persistence.rb
ruby -Imain/lib literal_exit.rb
ruby -Imain/lib d2.rb
for f in h6 state state_string exits formats_string;do ruby "$f.rb";done
ruby delta.rb
lean Initial.lean
lean Rows.lean
bash run handles test/assigned_test.rb
bash run handles test/plain_project_test.rb -n /allocate/
bash run handles ../handle.rb
bash run hash test/reassigned_test.rb
bash run hash ../hash_probe.rb
