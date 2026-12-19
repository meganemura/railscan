require "active_record"
require "factory_bot"
require "json"
require "digest"

ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:probes) { |t| t.string :label }

class Probe < ActiveRecord::Base
  def stamp = :original
  def mark = :collision
end

module Override
  def stamp = :different
end

FactoryBot.define do
  factory :probe do
    transient { mode { :ordinary } }
    after(:create) do |record, evaluator|
      case evaluator.mode
      when :singleton then record.define_singleton_method(:stamp) { :different }
      when :alias then record.singleton_class.alias_method(:stamp,:mark)
      when :prepend then record.singleton_class.prepend(Override)
      when :destination then record.define_singleton_method(:fresh) { :collision }
      when :private then record.singleton_class.send(:private,:stamp)
      end
    end
  end
end

# A negative filter for this exact runtime object. Never use it to
# enumerate receivers, justify future stability, or exclude refinements.
def matches?(receiver,original)
  method = Kernel.instance_method(:public_method).bind_call(receiver,:stamp)
  method == original.bind(receiver) && method.original_name == :stamp
rescue NameError
  false
end

def free?(receiver)
  lookup = Kernel.instance_method(:singleton_class).bind_call(receiver)
  ![:public_method_defined?,:protected_method_defined?,:private_method_defined?].any? do |q|
    Module.instance_method(q).bind_call(lookup,:fresh)
  end
end

def read(obj,method)
  obj.public_send(method)
rescue NoMethodError => e
  [:missing,e.name]
end

expected = Probe.instance_method(:stamp)
modes = [:ordinary,:singleton,:alias,:prepend,:destination,:private]
records = modes.map { FactoryBot.create(:probe,mode:_1) }
raise unless records.all? { _1.instance_of?(Probe) && _1.persisted? }
before = records.map { |x| [matches?(x,expected),free?(x),read(x,:stamp)] }
raise unless expected == Probe.instance_method(:stamp)
# Hypothetical rename in the disposable class only.
Probe.class_eval do
  alias_method :fresh,:stamp
  remove_method :stamp
end
modes.each_with_index do |mode,i|
  source,dest,old = before.fetch(i)
  after = read(records[i],:fresh)
  keep = source && dest
  raise unless keep == (mode == :ordinary) && keep == (after == old)
  puts JSON.generate(mode:,source:,dest:,old:,after:,keep:)
end
