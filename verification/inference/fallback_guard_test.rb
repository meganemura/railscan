# frozen_string_literal: true
require_relative "fallback_guard"

def methods(src)
  parse = Prism.parse(src)
  raise unless parse.success?
  nodes = [parse.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  nodes.grep(Prism::DefNode)
end

def check(fn,producer)
  site = FallbackGuard.pattern(fn) or return
  target = GuardedFallback.shape(producer) or raise
  result = GuardedFallback.solve(producer,{site:target,finders:true,dependencies:["ordinary Active Record finders"]})
  raise unless result[:excluded].empty?
  edge = {site:,producer:target,targets_complete:true,ordinary_not:true,array_missing:true,preserves:true,
    dependencies:["unique finder target, ordinary !, missing predicate on Array, no field mutation"]}
  proof = FallbackGuard.transfer(fn,result,edge)
  raise unless proof[:receiver].size == 2 && proof[:after] == ["::#{target[:model]}"]
  raise unless proof[:field_write].include?("Array") && proof[:exceptional].size == 1
  raise if FallbackGuard.transfer(fn,result,edge.merge(preserves:false))[:after]
  raise if FallbackGuard.transfer(fn,result,edge.merge(targets_complete:false))
  raise unless FallbackGuard.transfer(fn,result,edge.merge(array_missing:false))[:after].size == 2
  proof
end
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
    @item
  end
CODE
lookup,action = methods(src)
raise unless check(action,lookup)
["other","@item = 1","render"].each { |s| raise if FallbackGuard.pattern(methods(src.sub("return",s)).last) }
raise if FallbackGuard.pattern(methods(src.sub("@item.hidden?", "@other.hidden?")).last)
if ARGV.first
  root = File.join(ARGV.first,"app/controllers")
  %w[comments stories].each do |group|
    client = methods(File.read(File.join(root,"#{group}_controller.rb")))
    target = group == "comments" ? client.find { _1.name == :find_comment } :
      methods(File.read(File.join(root,"concerns/story_finder.rb"))).find { _1.name == :find_story }
    calls = client.filter_map { check(_1,target) }
    p [group,client.size,calls.size,calls.map { _1[:site][:send] }]
  end
end
