require "sqlite3"
require "prism"
require "digest"
path=ARGV.fetch(0)
raise unless Digest::SHA256.file(path).hexdigest=="6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020"
class Comment
  attr_reader :id,:comment
  def initialize(id,comment)
    @id,@comment=id,comment
  end
end
tree=Prism.parse_file(path).value
[tree.breadth_first_search{|n|Prism::ConstantWriteNode===n && n.name==:Tokens},
 tree.breadth_first_search{|n|Prism::DefNode===n && n.name==:tokenize}].each{|n|Comment.class_eval(n.slice)}
item=Comment.new(1,"ruby ruby go test")
tokens=Comment.tokenize([item]).first
raise unless tokens.comment.equal?(item) && tokens.count==3 && tokens.terms==%w[ruby test]
tokens.tokens<<42
raise unless tokens.tokens.last==42
begin
  Comment.tokenize([item,item])
  raise "expected constraint error"
rescue SQLite3::ConstraintException
end
