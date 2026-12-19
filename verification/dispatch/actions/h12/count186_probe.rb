require "prism"
require "digest"
file="#{ARGV.fetch(0)}/app/models/story.rb"
raise unless Digest::SHA256.file(file).hexdigest=="5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"
stack=[Prism.parse_file(file).value]
until stack.empty?
  n=stack.pop
  break if Prism::DefNode===n && n.name==:save_suggested_title_for_user!
  stack.concat(n.compact_child_nodes)
end
class Bucket186 < Array
  def find_by(**) = nil
  def build
    push(Row.new)
    last
  end
  Row=Struct.new(:title,:user_id) { def save! = true }
end
class Example186
  SUGGESTION_QUORUM=2
  attr_accessor :suggested_titles,:editor,:editing_from_suggestions,:moderation_reason,:title,:tags_was
  def tags = []
  def save = true
end
Example186.class_eval(n.slice)
obj=Example186.new
obj.suggested_titles=Bucket186.new
raise unless obj.save_suggested_title_for_user!("a",Struct.new(:id).new(1))==[["a",1]]
raise unless obj.save_suggested_title_for_user!("a",Struct.new(:id).new(2)).nil? && obj.title=="a"
obj.suggested_titles=Bucket186.new([Bucket186::Row.new(nil)])
raise unless obj.save_suggested_title_for_user!("a",Struct.new(:id).new(3)).include?([nil,1])
puts "array / nil / dirty association counterexample OK"
