require "active_support"
require "active_support/core_ext/module/delegation"
load "#{ARGV.fetch(0)}/app/models/comment_vote_hydrator.rb"
ary = [Object.new]
hydrator = CommentVoteHydrator.new(ary,nil)
window = CommentVoteHydrator::StoryThreadWindow
w = window.new(hydrator,0,1)
raise unless w.first.equal?(ary.first) && w.last.equal?(ary.last) && w[1].nil?
raise unless w.each { |x| x } == 1
begin
  w.each { }
  raise
rescue CommentsLoopedMultipleTimes
end
ary[0] = :foreign
raise unless w.first == :foreign && w.length == 1 && hydrator.size == 1
raise unless window.new(hydrator,0,1).each { break :exit } == :exit
raise unless hydrator[0..0] == [:foreign]
