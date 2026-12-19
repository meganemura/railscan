# frozen_string_literal: true
require_relative "identity_yield"
source = File.read(File.join(ARGV.fetch(0),"app/models/comment_vote_hydrator.rb"))
run = ->(s,type="::Comment") { IdentityYield.derive(s,"CommentVoteHydrator",type) }
proof = run.call(source) or raise
p proof
raise unless proof[:yielded] == "::Comment" && proof[:exception].last == "CommentsLoopedMultipleTimes"
raise unless run.call(source,"::Money?")[:yielded] == "::Money?"
raise if run.call(source,"untyped")
raise if run.call(source.sub("yield hydrate(c)","yield hydrate(nil)"))
raise if run.call(source.sub("return nil if comment.nil?","return nil if @user.nil?"))
raise if run.call(source.sub("@comments = comments","@comments = comments; @comments = []"))
