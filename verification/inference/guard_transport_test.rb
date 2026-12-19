# frozen_string_literal: true
require_relative "fallback_guard_test"
require_relative "guard_transport"

def transport(fn,target)
  proof = check(fn,target) or return []
  stmt = GuardTransport.first(fn) or return []
  key = [proof[:site][:source],stmt.location.start_offset,stmt.name]
  row = {complete:true,constant:(stmt.receiver.name if Prism::ConstantReadNode === stmt.receiver),
    preserves_lookup:true,dependencies:["closed ordinary target and loaded constant"]}
  raise unless GuardTransport.transfer(fn,proof,{}).empty?
  GuardTransport.transfer(fn,proof,{key=>row})
end

if ARGV.first
  app = File.join(ARGV.first,"app")
  %w[comments stories].each do |group|
    client = methods(File.read(File.join(app,"controllers/#{group}_controller.rb")))
    target = group == "comments" ? client.find { _1.name == :find_comment } :
      methods(File.read(File.join(app,"controllers/concerns/story_finder.rb"))).find { _1.name == :find_story }
    edges = client.flat_map { transport(_1,target) }
    edges.each do |edge|
      next if edge[:kind] == :receiver
      path = {Vote:"vote",InactiveUser:"inactive_user"}.fetch(edge[:target][:constant])
      fn = methods(File.read(File.join(app,"models/#{path}.rb"))).find { _1.name == edge[:site].last }
      binding = GuardTransport.bind(fn,edge) or raise
      p [binding[:parameter],binding[:types],binding[:scope]]
    end
    p edges.map { |e| [e[:site].last,e[:slot]] }
  end
end

def sample(expression)
  src = <<~CODE
    def lookup
      x = Item.find_by(key: key)
      x ||= Item.find(ids) if @viewer&.admin?
      if @viewer && x
        x.rank = 1
      end
      x
    end
    def action
      if !(@item = lookup) || @item.hidden?
        return
      end
      #{expression}
    end
  CODE
  target,client = methods(src)
  transport(client,target)
end
raise unless sample("Store.put(@item)").first[:slot] == 0
raise unless sample("Store.put(active: 1, item: @item)").first[:slot] == :item
raise unless sample("Store.put(item: @item, value: mutate)").first[:types] == ["::Item"]
raise unless sample("Store.put(value: mutate, item: @item)").empty?
raise unless sample("Store.put(item: @item, **extra)").empty?
raise unless sample("Store.put(*args, @item)").empty?
raise unless sample("mutate; Store.put(@item)").empty?
