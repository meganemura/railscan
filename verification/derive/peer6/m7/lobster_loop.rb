require_relative "forward_catalog"
require "active_support/core_ext/string/inflections"
app,ledger,out = ARGV
entries = JSON.parse(pin(ledger,"05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863"))
schema = pin("#{app}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
raise unless schema.split('create_table "suggested_titles"').fetch(1).split("  end").first.include?('t.string "title", limit: 150, default: "", null: false')
pin("#{app}/app/models/suggested_title.rb","eed3dedc5f439bf0dbca00bed2cbb2bdba893b89ccd76d405ecaeff3c639c261")
class LoopProbe
  attr_accessor :editor,:editing_from_suggestions,:moderation_reason,:title,:tags_was,:user,:draw,:early
  def self.application = self
  def self.read_only? = false
  Rails = self
  TrafficHelper = self
  def self.novelty_logo = nil
  def self.cached_current_intensity = 1
  def agent_is_spider? = early
  def params = {}
  def rand(*) = draw
  def tags = []
  def save = true
  def suggested_titles = @list
  def initialize(list=[]) = @list = list
end
class Suggestions < Array
  def find_by(*) = first
end
Item = Struct.new(:title,:id) { def save! = true }
records = [18,948,951].map do |i|
  key,ty = entries.fetch(i)
  (owner,side,name),path,digest,(line,start,stop),slot = JSON.parse(key)
  src = pin("#{app}/#{path}",digest)
  t = Prism.parse(src)
  raise unless t.success?
  nodes = [t.value]
  nodes.each { |x| nodes.concat(x.compact_child_nodes) }
  if i == 948
    nodes.grep(Prism::ConstantWriteNode).select { |n| [:TITLE_DROP_WORDS,:SUGGESTION_QUORUM].include?(n.name) }.each { |n| LoopProbe.class_eval(n.slice) }
  end
  n = nodes.grep(Prism::DefNode).find { |d| d.location.start_offset == start && d.location.end_offset == stop }
  raise unless n.name.to_s == name && n.location.start_line == line && side == "instance"
  child = [n]
  child.each { |x| child.concat(x.compact_child_nodes) }
  breaks = child.grep(Prism::BreakNode)
  raise unless breaks.one? && !breaks.first.arguments
  LoopProbe.class_eval(n.slice,path,line)
  [i,owner,name,ty,breaks.first.location.start_line,n.body.body.last.name.to_s]
end
p records
x = LoopProbe.new
x.early = true
raise unless x.set_traffic_style == true
x.early = false
x.user = true
x.draw = 1
raise unless x.set_traffic_style.nil?
x.draw = 0
raise unless x.set_traffic_style.size == 5
["", "one", "a"*45, "cat "*22].each { |s| x.title = s; raise unless x.title_as_slug.is_a?(String) }
[["x"],["x","x"],["x",nil]].each do |titles|
  probe = LoopProbe.new(Suggestions.new(titles.map { |s| Item.new(s) }))
  result = probe.save_suggested_title_for_user!("x",Item.new("x",1))
  expected = titles.count("x") == 2 ? nil : titles.tally.to_a
  raise unless result == expected
end
File.write(out,JSON.generate(records))
