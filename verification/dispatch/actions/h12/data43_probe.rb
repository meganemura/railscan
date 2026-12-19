require "sqlite3"
require "digest"
file = "#{ARGV.fetch(0)}/app/models/comment.rb"
raise unless Digest::SHA256.file(file).hexdigest == "6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020"
class Comment
end
Comment.class_eval(File.readlines(file)[187..202].join, file, 188)
row = Data.define(:id, :comment)
a,b = Comment.tokenize([row.new(1,"one two one"),row.new(2,"a")])
raise unless a.terms == %w[one two] && a.count == 3 && b.tokens.empty?
raise unless a.frozen? && !a.tokens.frozen?
a.tokens << 2
raise unless a.count == 4
begin
  a.terms
  raise "unexpected mixed sort"
rescue ArgumentError
end
raise unless Comment::Tokens.new(1, [2]).terms == [2]
raise unless Comment::Tokens.new(1, "abc").count == 3
