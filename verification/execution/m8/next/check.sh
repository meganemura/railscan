set -euo pipefail
cd "$(dirname "$0")"
ruby audit.rb
ruby ../dynamic.rb next/current/parameters
bash run shadow test/plain_shadow_test.rb
bash run shadow probe.rb
bash run flow test/collection_flow_test.rb
bash run flow probe.rb
bash run alias test/changed_reads_test.rb
ruby alias_test.rb
bash run review test/plain_dependency_test.rb
bash run review test/plain_ancestors_test.rb
bash run review test/plain_project_test.rb -n '/module_mixed|signature_directory/'
bash run loop test/project_results_test.rb -n '/partial_results|one_rejected/'
bash run core test/project_results_test.rb -n /hidden_normal_exits/
bash run core probe.rb
export LEAN_PATH=..:../lean
lean Effects.lean
ruby refresh.rb
lean Rows.lean
ruby h6.rb
ruby h6module.rb
bash run fixed29 test/plain_shadow_test.rb
bash run fixed29 probe.rb
bash run fixed29 variant.rb
bash run fixed11 test/collection_flow_test.rb
bash run fixed11 probe.rb
bash run fixed11 variant.rb
bash run write test/project_results_test.rb -n '/partial_results|one_rejected/'
ruby merged_class.rb
ruby merged.rb
bash run final29 test/plain_shadow_test.rb
bash run final11 test/collection_flow_test.rb
for d in final29 final11;do
  bash run "$d" probe.rb
  bash run "$d" variant.rb
done
