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
cat >"$app/app/controllers/totals_controller.rb" <<'ENDAPP'
class TotalsController < ActionController::Base
  around_action :prepare, only: :show
  def prepare
    @producer = GroupedTotals.new
    yield
  end
  def show
    hydrate
    head :ok
  end
  def hydrate
    if @user
      @visible_counts = @producer.counts
      @opaque_counts = GroupedTotals.new.opaque
      @mixed_counts = GroupedTotals.new.counts
    end
  end
  def override(value)
    @mixed_counts = value
  end
  def visible = @visible_counts
  def custom = @opaque_counts
  def mixed = @mixed_counts
end
ENDAPP
test_script=group_storage_test.rb
if [[ ${FACTORY_FIXTURE:-0} == 1 ]]; then
  test_script=group_factory_test.rb
  sed -i -e 's/@producer = GroupedTotals.new/@producer = Order.where(id: 1).first_or_initialize/' \
         -e 's/@producer.counts/@producer.summary_for(@orders)/' "$app/app/controllers/totals_controller.rb"
  cat >>"$app/app/models/order.rb" <<'MODEL'

class Order
  def summary_for(records)
    return Hash.new(0) if new_record?
    LineItem.where(order_id: records.map(&:id)).group(:quantity).count.tap { it.default = 0 }
  end
end
MODEL
fi
if [[ ${READ_FIXTURE:-0} == 1 ]]; then
  test_script=group_read_test.rb
  cat >>"$app/app/controllers/totals_controller.rb" <<'APP'

class TotalsController
  def count_for(key)
    return 0 unless @visible_counts
    @visible_counts[key]
  end
  def optional(key)
    return nil unless @opaque_counts
    @opaque_counts[key]
  end
  def uncertain(key)
    return 0 unless @mixed_counts
    @mixed_counts[key]
  end
  def wrong_guard(key)
    return 0 unless @user
    @visible_counts[key]
  end
end
APP
fi
if [[ ${JOIN_FIXTURE:-0} == 1 ]]; then
  test_script=group_join_test.rb
  cat >>"$app/app/controllers/totals_controller.rb" <<'APP'

class TotalsController
  def refresh
    @visible_counts = GroupedTotals.new.by_quantity
    @opaque_counts = GroupedTotals.new.counts
  end
  def clear
    @visible_counts = nil
  end
end
APP
fi
if [[ ${MODEL_FIXTURE:-0} == 1 ]]; then
  test_script=model_exit_test.rb
  cat >"$app/app/controllers/editor_controller.rb" <<'APP'
class EditorController < ActionController::Base
  def lookup(token)
    @item = Order.find_by(id: token)
  end
  def require_item(token)
    @item = Order.find_by!(id: token)
  end
  def draft(token)
    @item = Order.find_or_initialize_by(id: token)
  end
  def list(status)
    @items = Order.where(status: status)
  end
  def start
    @item = Order.new
  end
  def other(value)
    @item = value
  end
  def current = @item
  def guarded(token)
    return nil unless token
    @item = Order.find_by!(id: token)
  end
  def invalid(token)
    return false unless token
    @item = Order.find_by!(id: token)
  end
end
APP
fi
if [[ ${CHAIN_FIXTURE:-0} == 1 ]]; then
  test_script=chain_exit_test.rb
  cat >>"$app/app/controllers/editor_controller.rb" <<'APP'

class EditorController
  def present(token)
    @presented = sync(token)
  end
  def sync(token)
    @synced = load_record(token)
  end
  def load_record(token)
    @item = Order.where(id: token).first_or_initialize
  end
  def guarded_record(token)
    return nil unless token
    @item = load_record(token)
  end
  def detached(value)
    @item = value
  end
  def loop_a
    @item = loop_b
  end
  def loop_b
    @item = loop_a
  end
end
APP
fi
if [[ ${SCC_FIXTURE:-0} == 1 ]]; then
  test_script=normal_scc_test.rb
  cat >>"$app/app/controllers/editor_controller.rb" <<'APP'

class EditorController
  def resolve_primary(token)
    return load_record(token) if token
    @item = resolve_secondary(token)
  end
  def resolve_secondary(token)
    return nil if @stop
    @item = resolve_primary(token)
  end
  def selected(token)
    @item = resolve_secondary(token)
  end
  def unsafe_primary(token)
    return load_record(token) if token
    @item = unsafe_secondary(token)
  end
  def unsafe_secondary(token)
    return token if @stop
    @item = unsafe_primary(token)
  end
end
APP
fi
if [[ ${POLY_FIXTURE:-0} == 1 ]]; then
  test_script=poly_scc_test.rb
  cat >"$app/app/services/routing_cache.rb" <<'APP'
class RoutingCache
  def publish(item)
    @last = forward(item)
  end
  def forward(item)
    return item if @ready
    @last = retry_item(item)
  end
  def retry_item(record)
    @last = forward(record)
  end
  def optional(item)
    return nil if @skip
    @last = publish(item)
  end
  def changed(item)
    return item if @ready
    @last = replace(item)
  end
  def replace(record)
    @last = changed(record.to_s)
  end
  def no_exit(item)
    @last = no_exit(item)
  end
  def from_string
    publish("ok")
  end
  def from_number
    publish(7)
  end
end
APP
fi
if [[ ${BOUND_FIXTURE:-0} == 1 ]]; then
  test_script=write_bound_test.rb
  cat >"$app/app/services/annotation.rb" <<'APP'
class Annotation
  def annotate(item)
    item.note ||= "pending"
    item
  end
  def maybe(item)
    return nil if item.nil?
    return item if @skip
    item.note ||= "draft"
    item
  end
  def definitive
    annotate(Order.find_by!(id: 1))
  end
  def draft
    maybe(Order.find_by(id: 2))
  end
  def changed(item)
    item.note ||= "draft"
    item = nil
    item
  end
  def external(item)
    item.note ||= @input
    item
  end
end
APP
fi
if [[ ${HASH_BOUND_FIXTURE:-0} == 1 ]]; then
  test_script=hash_bound_test.rb
  cat >"$app/app/services/cache_hydrator.rb" <<'APP'
class CacheHydrator
  def initialize
    @notes = {1 => "first", 2 => "second"}
    @flags = {1 => true, 3 => true}
  end
  def hydrate(item)
    return nil if item.nil?
    return item if @user.nil?
    item.note ||= @notes[item.id]
    item.current_reply ||= @flags.key?(item.id)
    item
  end
  def fill(item)
    item.note ||= @notes[item.id]
    item
  end
  def mark(item)
    item.flagged ||= @flags.key?(item.id)
    item
  end
  def unsafe(item)
    item.note ||= @unknown[item.id]
    item
  end
end
APP
fi
if [[ ${COMPOUND_FIXTURE:-0} == 1 ]]; then
  test_script=compound_bound_test.rb
  cat >"$app/app/services/summary_hydrator.rb" <<'APP'
class SummaryHydrator
  def initialize
    @summaries = {1 => ["one"], 2 => ["two"]}
    @votes = {1 => {vote: 1, reason: "ok"}, 2 => {vote: 2, reason: "up"}}
    @replies = {2 => true}
  end
  def hydrate(comment)
    return nil if comment.nil?
    return comment if @user.nil?
    comment.current_vote ||= @votes[comment.id]
    comment.vote_summary ||= @summaries[comment.id]
    comment.current_reply ||= @replies.key?(comment.id)
    comment
  end
  def apply_summary(comment)
    comment.vote_summary ||= @summaries[comment.id]
    comment
  end
  def apply_vote(comment)
    comment.current_vote ||= @votes[comment.id]
    comment
  end
end
APP
fi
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
  export GROUP_FILTERS=1 GROUP_DECODER=1 GROUP_LOOKUP=after GROUP_STORAGE=$mode
  export GROUP_FACTORY=before
  if [[ ${FACTORY_FIXTURE:-0} == 1 ]]; then
    export GROUP_STORAGE=after GROUP_FACTORY=$mode
  fi
  if [[ ${READ_FIXTURE:-0} == 1 ]]; then
    export GROUP_FACTORY=after GROUP_READ=$mode
  fi
  if [[ ${JOIN_FIXTURE:-0} == 1 ]]; then
    export GROUP_STORAGE=before GROUP_READ=before GROUP_PROJECTION=after GROUP_JOIN=$mode
  fi
  if [[ ${MODEL_FIXTURE:-0} == 1 ]]; then
    export GROUP_STORAGE=before GROUP_READ=before GROUP_PROJECTION=after GROUP_JOIN=after ASSIGNMENT_EXIT=after DIRECT_EXIT=after
  fi
  if [[ ${CHAIN_FIXTURE:-0} == 1 ]]; then
    export CHAIN_EXIT=$mode
  fi
  if [[ ${SCC_FIXTURE:-0} == 1 ]]; then
    export CHAIN_EXIT=after NORMAL_SCC=$mode
  fi
  if [[ ${POLY_FIXTURE:-0} == 1 ]]; then
    export NORMAL_SCC=after WRITE_IDENTITY=after IDENTITY_BOUND=0 IDENTITY_NULLABLE=0 POLY_SCC=$mode
  fi
  if [[ ${BOUND_FIXTURE:-0} == 1 ]]; then
    export POLY_SCC=after POLY_CALL=after WRITE_BOUND=$mode
  fi
  if [[ ${HASH_BOUND_FIXTURE:-0} == 1 ]]; then
    export WRITE_BOUND=intersection HASH_BOUND=$mode
  fi
  if [[ ${COMPOUND_FIXTURE:-0} == 1 ]]; then
    export HASH_BOUND=after COMPOUND_BOUND=$mode
  fi
  for checker in scarp steep;do





    bash "$dir/delivery_run.sh" "$root" "$checker" parameters "$out/$checker-$mode" >"$out/$checker-$mode.log"
  done
done
ruby "$dir/delivery_audit.rb" "$out" before after "$out/after-audit.json"
for checker in scarp steep;do
  prior=$(find "$out/$checker-before" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  final=$(find "$out/$checker-after" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
  bundle exec ruby "$dir/delivery_positions.rb" "$root" "$prior/sig" "$final/sig" >"$out/$checker-after-pos.json"
  bundle exec ruby -Ilib "$dir/$test_script" "$root" "$final/report.json"
done
cmp "$out/scarp-after-pos.json" "$out/steep-after-pos.json"
