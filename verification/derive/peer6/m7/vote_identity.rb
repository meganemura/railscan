require_relative "vote_cache"
owner = Story.create!
user = User.create!
save = -> { owner.save_suggested_title_for_user!("y",user) }
save.call
rel = owner.suggested_titles
stored = rel.to_a.first
stale = rel.to_a
pending = rel.build(title:nil)
other = rel.build(title:nil)
snapshot = rel.to_a
raise unless pending.id.nil? && other.id.nil? && !pending.equal?(other)
tokens = {}.compare_by_identity
token = ->(x) { tokens[x] ||= tokens.size }
t = [stored,pending,other].map(&token)
def ids(rel,token) = rel.to_a.map(&token)
raise unless t == [0,1,2] && ids(rel,token) == t
cases = []
check = lambda do |action,key,live,expected|
  raise unless ids(rel,token) == live
  got = save.call
  raise unless got == expected && ids(rel,token) == live
  cases << {action:,key:,live:,nullable:got.any? { |k,_| k.nil? }}
end
rel.delete(pending)
check.call("drop",token[pending],[0,2],[["y",1],[nil,1]])
rel.delete(other)
check.call("drop",token[other],[0],[["y",1]])
raise unless ids(snapshot,token) == [0,1,2]
rel.reload
fresh = rel.first
raise unless fresh == stored && !fresh.equal?(stored)
check.call("replace",token[fresh],[3],[["y",1]])
stale.first.title = nil
check.call("dirty",token[stale.first],[3],[["y",1]])
rel.to_a.first.title = nil
check.call("dirty",token[fresh],[3],[[nil,1]])
raise unless SuggestedTitle.where(story_id:owner.id).pluck(:title) == ["y"]
File.write(ARGV.fetch(3),JSON.generate(cases))
