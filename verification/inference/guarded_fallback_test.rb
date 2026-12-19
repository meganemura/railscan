# frozen_string_literal: true
require_relative "guarded_fallback"
def proof(src,name)
  parse = Prism.parse(src)
  raise unless parse.success?
  fn = parse.value.breadth_first_search { |n| Prism::DefNode === n && n.name == name }
  site = GuardedFallback.shape(fn) or return
  facts = {site:,finders:true,stable_receiver:true,truthy_gate:true,missing_on_array:true,
    dependencies:["standard single-key find_by and find including array ids",
      "successful predicate requires a truthy receiver stable through fallback",
      "ordinary Array with missing setter and standard method_missing"]}
  narrow = GuardedFallback.solve(fn,facts)
  raise unless narrow[:excluded].size == 1 && narrow[:inputs].size == 3
  %i[stable_receiver truthy_gate missing_on_array].each do |key|
    wide = GuardedFallback.solve(fn,facts.merge(key=>false))
    raise unless wide[:excluded].empty? && wide[:type].include?("Array")
  end
  raise if GuardedFallback.solve(fn,facts.merge(finders:false))
  raise if GuardedFallback.solve(fn,facts.merge(site:site.merge(digest:"changed")))
  narrow
end
src = <<~CODE
  def fetch
    item = Item.find_by(code: code)
    item ||= Item.find(ids) if @actor&.admin?
    if @actor && item
      item.rank = 1
    end
    item
  end
CODE
raise unless proof(src,:fetch)[:type] == "::Item | nil"
["return item; item.rank = 1","@actor = nil","item = nil","item.rank = 1 if allowed"].each do |stmt|
  raise if proof(src.sub("item.rank = 1",stmt),:fetch)
end
raise if proof(src.sub("Item.find(ids)","Other.find(ids)"),:fetch)
if ARGV.first
  {"comments_controller"=>:find_comment,"concerns/story_finder"=>:find_story}.each do |file,name|
    result = proof(File.read(File.join(ARGV.first,"app/controllers/#{file}.rb")),name)
    p result.slice(:type,:inputs,:excluded,:verified)
  end
end
