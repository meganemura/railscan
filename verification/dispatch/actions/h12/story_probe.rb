require "prism"
require "digest"
path=ARGV.fetch(0)
raise unless Digest::SHA256.file(path).hexdigest=="5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"
m=Prism.parse_file(path).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:as_json}
klass=Class.new do
  attr_reader :short_id,:created_at,:title,:url,:score,:flags,:user_is_author,:comments_count,:markeddown_description,:description,:username
  def user = self
  def tags = []
  def short_id? = false
  def alternative = :outside
end
klass.class_eval(m.slice,path,m.location.start_line)
story=klass.new
raise if story.as_json.key?(:comments)
raise unless [story].map(&:as_json)==[story.as_json]
raise unless story.as_json(with_comments:[])[:comments]==[]
raise unless story.as_json(with_comments: :alternative)[:comments]==:outside
keys=Object.new
responses=[true,:alternative]
keys.define_singleton_method(:[]){|_|responses.shift}
raise unless story.as_json(keys)[:comments]==:outside
p story.as_json.keys
