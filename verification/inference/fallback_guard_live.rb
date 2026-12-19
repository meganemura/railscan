# frozen_string_literal: true
require_relative "guarded_fallback_live"

class Item
  def hidden? = false
  def visible? = true
end

class Lookup
  attr_reader :item
  def reject_hidden
    if !(@item = fetch) || @item.hidden?
      return
    end
    @item
  end
  def require_visible
    if !((@item = fetch) && @item.visible?)
      return
    end
    @item
  end
end

id = Item.first.id
[:reject_hidden,:require_visible].each do |action|
  raise unless Lookup.new(nil,id).public_send(action).nil?
  raise unless Lookup.new(Viewer.new,id).public_send(action).is_a?(Item)
  [[],[id]].each do |ids|
    lookup = Lookup.new(Viewer.new,ids,clear:true)
    begin
      lookup.public_send(action)
      raise "an invalid predicate returned normally"
    rescue NoMethodError => e
      raise unless e.name == (action == :reject_hidden ? :hidden? : :visible?)
      raise unless e.receiver.equal?(lookup.item) && lookup.item.map(&:id) == ids
    end
  end
end
puts "4 ordinary caller results and 4 exceptional predicates with the array still stored"

require_relative "fallback_guard"
def method_node(path,name)
  Prism.parse_file(path).value.breadth_first_search { |n| Prism::DefNode === n && n.name == name }
end
lookup_node = method_node(File.expand_path("guarded_fallback_live.rb",__dir__),:fetch)
target = GuardedFallback.shape(lookup_node) or raise
producer = GuardedFallback.solve(lookup_node,{site:target,finders:true,dependencies:["SQLite single primary key"]})
raise unless producer[:type] == "::Item | nil | ::Array[::Item]"
[:reject_hidden,:require_visible].each do |name|
  fn = method_node(__FILE__,name)
  site = FallbackGuard.pattern(fn) or raise
  proof = FallbackGuard.transfer(fn,producer,{site:,producer:target,targets_complete:true,
    ordinary_not:true,array_missing:!Array.method_defined?(site[:selector]),preserves:true,
    dependencies:["fixed Lookup dispatch, standard Array and no field mutation by Item predicates"]})
  raise unless proof[:after] == ["::Item"] && proof[:exceptional] == ["::Array[::Item]"]
end
