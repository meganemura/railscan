#!/usr/bin/env bash
# Synthetic scope replay directory and fresh output
set -eu
dir=$(dirname "$(realpath "$0")")
mkdir "$2"
out=$(realpath "$2")
app="$out/source"
cp -r "$(realpath "$1/source")" "$app"
cat >"$app/app/services/grouped_totals.rb" <<'SRC'
class GroupedTotals
  def counts
    return Hash.new(0) if @skip
    Order.group(:coupon_id).count.tap { |totals| totals.default = 0 }
  end

  def by_quantity
    LineItem.group(:quantity).count.tap { it.default = 0 }
  end

  def scoped(stories)
    return Hash.new(0) if @skip
    Order.where(id: stories.map(&:id)).where("id > ?", 1).where.not(id: 7)
      .group(:coupon_id).count.tap { it.default = 0 }
  end

  def total_for(key) = counts[key]
  def custom_for(key) = opaque[key]
  def missing(key) = double[key]
  def by_key(key) = by_quantity[key]
  def altered(key) = counts.merge({})[key]

  def double
    Order.group(:id).group(:coupon_id).count.tap { it.default = 0 }
  end

  def opaque

    Order.group(:customer_id).count.tap { it.default = 0 }
  end
end
SRC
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
export CTOR_HOSTS="$out/hosts.json"
(cd "$app"; RAILS_ENV=development bundle exec ruby bin/rails runner "$dir/constructor_hosts.rb")
source <(sed -n '/^source /,/^for checker/{ /^for checker/d;p; }' "$dir/replay_envread.sh")
for mode in before after;do
  export GROUP_TAP=after
  export GROUP_FILTERS=1 GROUP_DECODER=1 GROUP_LOOKUP=$mode
  for checker in scarp steep;do
    bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" before after "$out/after-audit.json"
for checker in scarp steep;do
  prior=$(find "$out/$checker-before" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  final=$(find "$out/$checker-after" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$prior/sig" "$final/sig" >"$out/$checker-after-pos.json"
  bundle exec ruby -Ilib "$dir/group_lookup_test.rb" "$root" "$final/report.json"
done
cmp "$out/scarp-after-pos.json" "$out/steep-after-pos.json"
