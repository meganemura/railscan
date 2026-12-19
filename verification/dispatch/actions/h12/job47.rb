require "digest"
require "json"
out = ARGV.fetch(0)
system(RbConfig.ruby, "#{__dir__}/data43.rb",out,exception:true)
held = ENV.fetch("HOLD","").split(",")
pins = {"jobs/hotspot_index_job"=>"7a8b5912100a64f6065db4d352d633b63ccd05505c19481c8a671304a4a9ccde",
        "models/mod_notification"=>"bc3ebfa132c71a0d6295fcb1dfd43ca2ea978193c2cf53414bf39ead7870e53f"}
pins.each { |f,h| raise unless Digest::SHA256.file("#{out}/app/#{f}.rb").hexdigest == h }
dir = "#{out}/sig/sigfactory"
job = File.read("tmp/pre-data43/hotspot_index_job.rbs")
notice = File.read("tmp/pre-data43/mod_notification.rbs")
doc = File.read("#{dir}/hotspot_doc.rbs")
entry = %w[closed_enqueue persisted_comment gid_success stable_perform no_external_sync no_external_notice]
returns = %w[stable_notice standard_filter_map standard_find_or_create rescue_nil closed_moderator_scope]
typed = !held.intersect?(entry)
if typed
  job.sub!("perform: (untyped comment", "perform: (::Comment comment") or raise
  doc.sub!("self.sync!: (untyped comment", "self.sync!: (::Comment comment") or raise
  notice.sub!("self.notice_hotspot: (untyped comment", "self.notice_hotspot: (::Comment comment") or raise
end
result = !held.intersect?(returns)
if result
  notice.gsub!(/^  def self\.notice(?:!|_story|_hotspot|_comment): .*$/) { |s| s.sub("::Array[untyped]", "::Array[::ModNotification]") }
  job.sub!(/^(  def perform: .* -> )untyped$/) { $1 + "(::Array[::ModNotification] | nil)" } or raise
end
File.write("#{dir}/hotspot_index_job.rbs",job)
File.write("#{dir}/hotspot_doc.rbs",doc)
File.write("#{dir}/mod_notification.rbs",notice)
File.write("#{out}/job47-proof.json",JSON.pretty_generate({pins:,entry:,returns:,typed:,result:}))
raise unless Digest::SHA256.file("#{out}/app/models/story.rb").hexdigest == "5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa"
direct = %w[closed_direct_notice stable_comment_and_story]
if !direct.intersect?(held)
  notice.sub!("self.notice_story: (untyped story", "self.notice_story: (::Story story") or raise
  notice.sub!("self.notice_comment: (untyped comment", "self.notice_comment: (::Comment comment") or raise
  if typed && !held.include?("standard_batches")
    notice.sub!("self.notice!: (untyped notifiable, untyped reason", "self.notice!: ((::Comment | ::Story) notifiable, ::String reason") or raise
  end
end
enqueue = %w[standard_enqueue job_or_false normal_guard]
if !enqueue.intersect?(held)
  file = "#{dir}/comment.rbs"
  text = File.read(file)
  text.sub!(/^(  def enqueue_hotspot_index: .* -> )untyped$/) { $1 + "(::HotspotIndexJob | false | nil)" } or raise
  File.write(file,text)
end
File.write("#{dir}/mod_notification.rbs",notice)
File.write("#{out}/job48-proof.json",JSON.pretty_generate({direct:,enqueue:,held:,inner: entry + direct + ["standard_batches"]}))
