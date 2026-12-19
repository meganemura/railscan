require_relative "thread_size"
root="verification/targets/lobsters/app"
model=pin(root+"/models/comment.rb","6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020")
raise unless model.include?("count(*) over (partition by comments.story_id) as thread_size")
pin(root+"/views/comments/_threads.html.erb","de1d2f788e04ae767211cb2839a3fc8f83ea196983d308f74b6e9978767b8564")
pin(root+"/views/comments/_thread_to_tree.html.erb","c26513f98508ca7c4ec9b21859516d42bc62b05d7bdd178b98c5191343f681c4")
WindowRow=Data.define(:story_id,:thread_size)
StoryKey=Data.define(:id)
def check_window(ids,keys,shrink:false)
  freq=ids.tally
  rows=ids.map{|id|WindowRow.new(id,freq.fetch(id))}
  h=CommentVoteHydrator.new(rows,nil)
  seen=[]
  begin
    h.each_thread(keys.map{|id|StoryKey.new(id)}) do |_,window|
      rows.pop if shrink
      window.each{|row|seen<<row}
    end
    [seen,:normal]
  rescue ArgumentError => e
    raise unless e.message=="comments are not sorted by story"
    [seen,:raise]
  end
end
runs=Hash.new(0)
(0..5).each do |len|
  [1,2,3].repeated_permutation(len) do |ids|
    [1,2,3].permutation do |keys|
      seen,exit_kind=check_window(ids,keys)
      raise if seen.include?(nil)
      runs[exit_kind]+=1
    end
  end
end
raise unless runs.values.sum==2184
raise unless check_window([1,2,1],[1,1]).first.last.nil?
raise unless check_window([1,1],[1],shrink:true).first.last.nil?
p runs
sig=File.read("#{ARGV.fetch(0)}/thread_window.rbs")
klass=RBS::Parser.parse_signature(sig).last.last
raise unless klass.name.to_s=="::CommentVoteHydrator::StoryThreadWindow" && klass.members.one?
member=klass.members.first
raise unless member.name==:each && member.kind==:instance && member.overloads.one?
type=member.overloads.first.method_type
raise unless type.block.required && type.block.type.required_positionals.one? &&
  type.block.type.required_positionals.first.type.to_s=="::Comment" && type.type.return_type.to_s=="::Integer"
def direct
  h=CommentVoteHydrator.new([WindowRow.new(1,1)],nil)
  CommentVoteHydrator::StoryThreadWindow.new(h,0,1)
end
raise unless direct.each{|_|:ignored}==1
raise unless direct.each{|_|break :escaped}==:escaped
