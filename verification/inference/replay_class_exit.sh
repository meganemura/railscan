#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
file="$app/app/services/filter_query.rb"
sed -i '/^  def invalidate/,/^  end/{
/@results_count = 0/a\    @results = selected_model.none
}' "$file"
cat >>"$file" <<'RB'
class FilterQuery
  def selected_model
    @orders ? Order : Coupon
  end

  def empty_set
    return selected_model.none if @skip
    selected_model.none
  end
end
RB
unset DATABASE_URL
RAILS_ENV=development SIGFACTORY_CHECKER=scarp bundle exec ruby -Ilib -rsigfactory -e 'Dir.chdir(ARGV.first);exit Sigfactory::CLI.new.run(["rbs"])' "$app" >"$out/setup.log"
mkdir -p "$out/artifact/.sigfactory"
cp -a "$app"/{app,test,sig,Steepfile,lib} "$out/artifact/"
cp "$app/.sigfactory/facts.json" "$out/artifact/.sigfactory/"
bundle exec ruby "$dir/task_scope.rb" "$out/artifact" "$out/overlay"
root="$out/overlay"
export PARAM_CLOSED=1 PARAM_KEYS=1
export PARAM_COUNTS=1
(cd "$app" && COUNT_BOOT="$out/boot.json" RAILS_ENV=development bundle exec ruby bin/rails runner "$dir/count_boot.rb")
export COUNT_BOOT="$out/boot.json"
export COUNT_SCOPES=1
export COUNT_BRANCHES=1
export QUERY_EFFECTS=1
export COUNT_REGION=1
export COUNT_TOTAL=1
export COUNT_LAZY=1
export COUNT_ARITHMETIC=1
export COUNT_FAMILY=1
export COUNT_INTERSECTION=1
export CONTEXT_INPUT=1 CALLBACK_CONTEXT=1 CONCERN_CONTEXT=1
for checker in scarp steep;do
  for mode in control;do
    PARENT_CONTEXT=1 bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
export PARENT_CONTEXT=1
