# frozen_string_literal: true

# In the shop only, after loading config/environment in a fresh process.
# No method of an external application is called by this experiment.
require_relative "../../lib/sigfactory/reflect"

module ScopeOwner
  module_function

  def observe(relation)
    entry = relation.method(:newest_first)
    query = relation.method(:order)
    value = entry.call
    [entry.owner, entry.source_location, query.owner, value.is_a?(ActiveRecord::Relation) ? value.model.name : value]
  end

  def run
    raise "wrong fixture" unless File.realpath(Dir.pwd) == File.realpath(File.expand_path("../../test/fixture/shop", __dir__))
    raise "memory only" unless ActiveRecord::Base.connection_db_config.database == ":memory:"
    ActiveRecord::Base.singleton_class.prepend(Sigfactory::Reflect::ScopeRecorder)
    ActiveRecord::Schema.verbose = false
    load "db/schema.rb"
    original = Order.placed
    observed = observe(original)
    recorded = Sigfactory::Reflect::SCOPE_EXTENSIONS.fetch(Order).fetch("placed")
    raise "unexpected extension" unless observed[0].name.nil? &&
      observed[1] == [File.expand_path("app/models/order.rb"), 21] &&
      observed[2] == ActiveRecord::QueryMethods && observed[3] == "Order"
    raise "recorder and runtime must differ" if recorded.equal?(observed[0])
    raise "different declaration" unless recorded.instance_method(:newest_first).source_location == observed[1]
    raise "unstable repeated scope" unless observe(Order.placed) == observed

    Order.scope(:alternate, -> { all }) do
      def newest_first = :foreign
    end
    alternate = Order.alternate
    other = observe(alternate)
    raise "same owner" if other.first.equal?(observed.first)
    raise "scope collision" unless other.last == :foreign &&
      observe(original.alternate) == other && observe(alternate.placed) == observed &&
      observe(original.merge(alternate)) == other && observe(alternate.merge(original)) == observed
    shadow = Module.new do
      def order(*) = :replaced
    end
    changed = observe(original.extending(shadow))
    raise "missing query override" unless changed.take(2) == observed.take(2) &&
      changed[2] == shadow && changed[3] == :replaced && observe(original) == observed
    { same_source_distinct_owners: true, ordinary: observed.last, alternate: other.last,
      changed_dependency: changed.last, restored: observe(original).last }
  end
end

puts ScopeOwner.run.inspect if $PROGRAM_NAME == __FILE__
