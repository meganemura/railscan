require "prism"
require "sqlite3"
require "digest"
require "json"
require "rbs"
dir,mode=ARGV
file="verification/targets/lobsters/app/models/comment.rb"
src=File.read(file)
raise unless Digest::SHA256.hexdigest(src)=="6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020"
nodes=Prism.parse(src).value.statements.body.first.body.body
data=nodes.grep(Prism::ConstantWriteNode).find{|n|n.name==:Tokens}
method=nodes.grep(Prism::DefNode).find{|n|n.name==:tokenize}
raise unless data.value.receiver.slice=="Data" && data.value.name==:define
fields=data.value.arguments.arguments.map(&:unescaped)
raise unless method.slice.include?("Tokens.new(c, tokens_by_id.fetch(c.id, []))") &&
  method.slice.include?(".group_by(&:first).transform_values { |rows| rows.map(&:last) }") &&
  method.slice.include?('SQLite3::Database.new(":memory:")')
if !mode
  File.write("#{dir}/token_fields.json",JSON.generate(fields))
  exit
end
raise unless SQLite3::VERSION=="2.10.2"
# Only the pinned two definitions in a fresh process and synthetic receiver.
class Comment
  attr_reader :id,:comment
  def initialize(id,body)
    @id=id
    @comment=body
  end
end
[data,method].each{|n|Comment.class_eval(n.slice,file,n.location.start_line)}
comments=[Comment.new(1,"a be"),Comment.new(2,"Two two three"),Comment.new(3,"four")]
items=Comment.tokenize(comments)
p items.map(&:tokens)
raise unless items.map(&:comment)==comments && items.map{|t|t.tokens.sort}==[[],%w[three two two],%w[four]]
raise unless items.map(&:count)==[0,3,1] && items[1].terms==%w[three two]
bad=Comment::Tokens.new(nil,[])
items.first.tokens<<42
raise unless bad.comment.nil? && items.first.tokens.first==42
extra=File.read("#{dir}/token_readers.rbs")
decl=RBS::Parser.parse_signature(extra).last.fetch(0)
raise unless decl.name.to_s=="::Comment::Tokens" && decl.members.map{|m|[m.name,m.overloads.first.method_type.to_s]}==
  [[:comment,"() -> ::Comment"],[:tokens,"() -> ::Array[::String]"]]
p [fields,items.size]
