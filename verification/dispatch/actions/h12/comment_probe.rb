require "digest"
require "prism"
file=ARGV.fetch(0)
raise unless Digest::SHA256.file(file).hexdigest=="6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020"
method=Prism.parse_file(file).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:as_json}
module Routes
  def self.comment_short_id_url(*) = "short"
  def self.comment_target_url(*) = "long"
end
klass=Class.new do
  attr_accessor :short_id,:created_at,:last_edited_at,:is_deleted,:is_moderated,:score,:flags,:depth,:comment,:markeddown_comment,:username
  def user = self
  def parent_comment = nil
  def gone_text = "gone"
  def is_gone? = is_deleted
  def alternative = 42
end
klass.class_eval(method.slice,file,method.location.start_line)
obj=klass.new
obj.comment="text"
obj.markeddown_comment="html"
obj.username="user"
raise unless obj.as_json.values_at(:comment,:comment_plain)==["html","text"]
obj.is_deleted=true
raise unless obj.as_json.values_at(:comment,:comment_plain)==["<em>gone</em>","gone"]
obj.username=:alternative
raise unless obj.as_json[:commenting_user]==42
p obj.as_json.keys
