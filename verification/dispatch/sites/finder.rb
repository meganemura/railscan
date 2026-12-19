require_relative "../../../tmp/two/result_graph"

# Fixed reviewed bodies only. Conditional normal-return equations, never
# infer closure from equality of Method objects or successful examples.
def solve(gaps)
  inputs = {slash: [:bang], bang: [:lookup], lookup: [], banned: [:predicate], predicate: []}
  values = {lookup: ["Domain"], predicate: ["bool"]}
  equations = inputs.to_h do |name,deps|
    [name,Inference::Equation.new(values.fetch(name,[]),deps,(gaps.include?(name) || (name == :bang && gaps.include?(:miss))) ? [name] : [])]
  end
  answers = Inference::ResultGraph.new(equations).solve
  [:slash,:banned].to_h do |key|
    a = answers.fetch(key)
    [key,a.settled? ? a.values.to_a : ["untyped"]]
  end
end

# The miss arm must raise. Only the truthy projection of find_by flows
# into the normal result. An unverified raise is a gap on the join.
clean = solve([])
raise unless clean == {slash:["Domain"],banned:["bool"]}
[:lookup,:miss,:bang,:slash].each do |gap|
  raise unless solve([gap]) == clean.merge(slash:["untyped"])
end
raise unless solve([:predicate]) == clean.merge(banned:["untyped"])
record = Domain.create!(domain:"example.org")
fetch = -> { Domain / record.domain }
begin
  Domain / "absent.example.org"
  raise "expected missing record"
rescue ActiveRecord::RecordNotFound
end
alter_lookup = true
Domain.after_find do
  next unless alter_lookup
  Domain.define_singleton_method(:find_by) { |*| :outside }
end
snapshot = -> { [:/,:find_by!,:find_by].map { Domain.method(_1) } }
before = snapshot.call
first = fetch.call
after = snapshot.call
second = fetch.call
unchanged = before.zip(after).map { |a,b| a == b }
raise unless unchanged == [true,true,false] && first.is_a?(Domain) && second == :outside
raise unless record.banned? == false
puts JSON.generate(unchanged:,returns:[first.class,second.class].map(&:name),
  conditional:clean,after_callback:solve([:lookup]),open:solve([:slash,:banned]),accepted:false)
alter_lookup = false
Domain.singleton_class.remove_method(:find_by)
raise unless snapshot.call == before
fake_relation = Object.new
def fake_relation.raise_record_not_found_exception! = :returned
Domain.define_singleton_method(:where) { |*| fake_relation }
miss = Domain / "absent.example.org"
raise unless snapshot.call == before && miss == :returned
puts JSON.generate(same_three:true,miss:,conditional:solve([:miss]),accepted:false)

Domain.singleton_class.remove_method(:where)
# The key exists throughout this nested call. No concurrent writer needed.
nested = []
reenter = true
all_methods = -> { snapshot.call + [Domain.method(:where)] }
Domain.after_find do
  next unless reenter
  next if Thread.current[:inside_probe]
  Thread.current[:inside_probe] = true
  begin
    Domain.define_singleton_method(:find_by) { |*| :transient }
    nested << fetch.call
  ensure
    Domain.singleton_class.remove_method(:find_by)
    Thread.current[:inside_probe] = nil
  end
end
baseline = all_methods.call
outer = fetch.call
raise unless outer.is_a?(Domain) && nested == [:transient] && baseline == all_methods.call

reenter = false
# Even a real successful lookup can invalidate its own key before returning.
Domain.after_find do |row|
  Domain.unscoped.where(id:row.id).delete_all
end
first_hit = fetch.call
raise unless first_hit.persisted?
begin
  fetch.call
  raise "stale key"
rescue ActiveRecord::RecordNotFound
  raise unless nested == [:transient] && baseline == all_methods.call
  puts JSON.generate(same_four:baseline == all_methods.call,nested:,persisted:first_hit.persisted?,
    next_result:"RecordNotFound",accepted:false)
end
