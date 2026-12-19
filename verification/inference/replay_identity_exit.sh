#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/services/hydrator.rb" <<'RB'
class Hydrator
  def hydrate(item)
    return nil if item.nil?
    return item if @skip
    @calls = 1
    item
  end

  def first
    hydrate(Coupon.first)
  end

  def active
    hydrate(Coupon.first!)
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
for checker in scarp steep;do
  for mode in control identities;do
    bash "$dir/delivery_run.sh" "$root" "$checker" "$mode" "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
  latest=$(find "$out/$checker-identities" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/0/sig" "$latest/sig" >"$out/$checker-pos.json"
done
ruby "$dir/delivery_audit.rb" "$out" control identities "$out/audit.json"
cmp "$out/scarp-pos.json" "$out/steep-pos.json"
for mode in bound nullable project;do
  for checker in scarp steep;do
    IDENTITY_PROJECT=$([[ $mode == project ]] && echo 1 || echo 0) IDENTITY_NULLABLE=$([[ $mode == nullable ]] && echo 1 || echo 0) IDENTITY_BOUND=$([[ $mode != project ]] && echo 1 || echo 0) bash "$dir/delivery_run.sh" "$root" "$checker" identities "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
  ruby "$dir/delivery_audit.rb" "$out" control "$mode" "$out/$mode.json"
done
for checker in scarp steep;do
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$out/$checker-control/0/sig" "$out/$checker-project/1/sig" >"$out/$checker-project.json"
  bundle exec ruby -Ilib "$dir/identity_exit_test.rb" "$root" "$out/$checker-project/1/report.json"
done
cmp "$out/scarp-project.json" "$out/steep-project.json"
ruby -rjson - "$out/project.json" <<'RB'
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["shared"].size == 2
audit["results"].each { |r| raise unless r.values_at("invalidated","lost","added","removed").all?(&:empty?) }
RB
