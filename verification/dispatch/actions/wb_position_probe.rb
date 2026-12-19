require "active_support"
require "active_support/concern"
require "digest"
src=File.read(ARGV.fetch(0)+"/app/models/concerns/positionable.rb")
raise unless Digest::SHA256.hexdigest(src)=="03e80410a78f3c46e301dafa6e76c96b3911e37402ee6e63cae516116f46833a"
module_eval_target=Module.new
module_eval_target.module_eval(src)
class Host
  def self.scope(*) = nil
  def self.around_create(*) = nil
  def self.after_save_commit(*) = nil
  attr_accessor :book
  def score = position_as_percentage
end
Host.include(module_eval_target.const_get(:Positionable))
Host.positioned_within :book, association: :leaves, filter: :active
class List
  def active = self
  def positioned = self
  def excluding(*) = self
  def before(*) = self
  def count = 2
  def alternate = :different
end
item=Host.new
begin
  item.score
  raise "missing nil rejection"
rescue NoMethodError => e
  raise unless e.name==:leaves
end
item.book=Struct.new(:leaves).new(List.new)
raise unless item.score==150.0 && Float===item.score
first=Host.instance_method(:all_positioned_siblings)
Host.positioned_within :book, association: :leaves, filter: :alternate
second=Host.instance_method(:all_positioned_siblings)
raise unless first.owner==second.owner && first.source_location==second.source_location
begin
  item.score
  raise "stale closure"
rescue NoMethodError => e
  raise unless e.name==:positioned
end
p [:nil_stopped,:float,:same_owner_same_location_changed_capture]
