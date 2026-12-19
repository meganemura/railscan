require "json"
require "digest"
require "rbs"
require "active_record"
dir=ARGV.first
def pinned(path,sha)
  raise path unless Digest::SHA256.file(path).hexdigest==sha
  File.read(path)
end
root="verification/targets/lobsters"
models=pinned("#{root}/app/models/vote.rb","b23304fcfdc2b7eda975c7d1fca8a51ee234b3d0d5f8d0294284d50f3600ab77")
body=models.split("def self.story_votes_by_user_for_story_ids_hash").fetch(1).split(/^  end/).first
raise unless body.include?("memo[v.story_id] = {vote: v.vote, reason: v.reason}") && body.include?("comment_id: nil")
schema=pinned("#{root}/db/schema.rb","4b7a50b5b1f216a145c273d7cbf39af39633a731f27b4f11c92ec525d1791b10")
votes=schema.split('create_table "votes",').fetch(1).split(/^  end/).first
raise unless votes.include?('t.bigint "story_id", null: false') && votes.include?('t.integer "vote", limit: 1, null: false') &&
  votes.match?(/t.string "reason".*null: false/)
sites=JSON.parse(pinned("#{dir}/search_sites.json","789e1c71b46437ce0b8632013ea88bcd218bfa211308b1be556da5e1902f37c5"))
raise unless sites.fetch("sites").first.last.include?("r.current_vote, r.current_vote_reason = votes[r.headline_id]&.values_at(:vote, :reason)")
rbs=pinned("#{dir}/attributes.rbs","8ffb88917a787b22568a478896aeccd4f190ea1bb34ec824ba81645e2a356d88")
topic=RBS::Parser.parse_signature(rbs).last.find{|d|d.name.to_s=="::Topic"}
raise unless %i[current_vote current_vote= current_vote_reason current_vote_reason=].all?{|k|topic.members.any?{|m|m.name==k}}
raise unless ActiveRecord::VERSION::STRING=="8.1.4.1"
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
ActiveRecord::Base.connection.create_table(:topic_probes)
class TopicProbe < ActiveRecord::Base
  attribute :current_vote,:integer
  attribute :current_vote_reason,:string
end
probe=TopicProbe.new
examples=[[],[[1,1,"a"]],[[1,1,"a"],[1,-1,"b"]],[[2,1,"a"]]]
got=examples.map do |rows|
  memo=rows.each_with_object({}){|(id,v,s),m|m[id]={vote:v,reason:s}}
  probe.current_vote,probe.current_vote_reason=memo[1]&.values_at(:vote,:reason)
  [probe.current_vote,probe.current_vote_reason]
end
raise unless got==[[nil,nil],[1,"a"],[-1,"b"],[nil,nil]]
p got
