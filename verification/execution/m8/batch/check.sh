set -eu
cd "$(dirname "$0")"
source env.sh
ruby -rscarp -e 'raise unless Scarp::VERSION=="0.3.2"'
ruby -Imain/lib scope.rb
FIX=1 ruby -Imain/lib reflect.rb
bash run main test/scope_bodies_test.rb
bash run main test/reassigned_test.rb
bash run main test/project_results_test.rb -n /scarp_passes_a_hash/
bash run on test/results_test.rb
bash run on test/outline_test.rb -n /alias/
for d in hold recover;do
 (cd "$d";rbs-inline --output=sig/generated lib)
 cmp "$d/sig/generated/sigfactory/project.rbs" regenerated.rbs
done
for c in steep scarp;do
 export SIGFACTORY_CHECKER=$c
 for d in hold recover;do
  bash run "$d" test/block_break_test.rb
  bash run "$d" ../break.rb
 done
 bash run main ../hash.rb
 bash run hashfix ../hash.rb
 SIGFACTORY_OVERRIDES_ALIASES=0 bash run on ../alias.rb
 SIGFACTORY_OVERRIDES_ALIASES=1 bash run on ../alias.rb
 SIGFACTORY_OVERRIDES_ALIASES=1 bash run fixed ../alias.rb
done
(cd ../lean;lean -o SourceExits.olean SourceExits.lean;LEAN_PATH=. lean -o Body.olean Body.lean)
LEAN_PATH=../lean lean Alias.lean
ruby delta.rb
