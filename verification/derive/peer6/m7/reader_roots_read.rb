require_relative "lb_setter_read"
dir=ARGV.fetch(0)
base=members("#{dir}/isolated.rbs")
old=JSON.load_file("#{dir}/isolated.json")
keys=JSON.load_file("#{dir}/live.json")
raise unless keys.size==20 && keys.uniq.size==20 && base.size==30
bindings={
  346=>%w[::FlaggedCommenters period],566=>%w[::CommentVoteHydrator::StoryThreadWindow size],
  600=>%w[::FlaggedCommenters interval],601=>%w[::FlaggedCommenters cache_time],
  717=>%w[::Message recipient_username],824=>%w[::Search searcher],826=>%w[::Search invalid_because],
  846=>%w[::ShortId klass],850=>%w[::ShortId::CandidateId klass],853=>%w[::ShortId::CandidateId id]
}
counts=(keys+[nil]).each_with_index.map do |key,i|
  cut=case key
  when nil then []
  when "interval" then [346,600]
  when "ago" then [346]
  when "sql","window" then [566]
  when "period" then [600]
  when "controllers/users_controller","helpers/application_helper" then [600,601]
  when "minutes" then [601]
  when "message","username" then [717]
  when "search" then [824]
  when "messages" then [826]
  when "Comment","Hat","Message","ModMail","Story" then [846,850]
  when "relay" then [850]
  when "random","downcase" then [853]
  else raise key
  end
  want=old.dup
  cut.each{|n|want[n]=nil}
  raise unless JSON.load_file("#{dir}/roots#{i}.json")==want && want[977].nil?
  expect=base.except(*cut.map{|n|bindings.fetch(n)})
  raise key.to_s unless members("#{dir}/roots#{i}.rbs")==expect
  cut.size
end
p counts.tally
