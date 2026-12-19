require "fileutils"
require "tmpdir"
require "json"
require "digest"
root = File.expand_path(ARGV.fetch(0))
held = ENV.fetch("HOLD","").split(",")
Dir.mktmpdir do |dir|
  FileUtils.ln_s("#{root}/app","#{dir}/app")
  FileUtils.ln_s("#{root}/splat51.json","#{dir}/base.json")
  FileUtils.mkdir_p("#{dir}/sig")
  FileUtils.ln_s(File.expand_path("tmp/pre-notify52"),"#{dir}/sig/sigfactory")
  system(RbConfig.ruby,"#{__dir__}/../lb_job_paths.rb",dir,"#{dir}/paths",exception:true)
  FileUtils.cp("#{dir}/paths.json","#{root}/notify-paths53.json")
end
src = "#{root}/app/models/user.rb"
text = File.read(src)
base = File.read("tmp/pre-notify52/user.rbs")
deps = {"comment"=>%w[email_replies pushover_replies email_mentions],
        "message"=>%w[email_messages pushover_messages],
        "mod_mail_message"=>%w[pushover_messages]}
proof = JSON.parse(File.read("#{root}/notify-paths53.json"))
proof["ledger"].each do |row|
  key = row["job"].delete_prefix("Notify").delete_suffix("Job").gsub(/([a-z])([A-Z])/,'\1_\2').downcase
  fields = deps.fetch(key)
  fields.each do |field|
    raise field unless text.match?(/^    s\.boolean :#{field}, default: false$/)
    raise field unless base.include?("  def #{field}: () -> untyped")
  end
  row["predicates"] = fields
  row["requires"] = fields + %w[generated_lookup stable_boolean no_prepend]
  held << key if row["edits"].size != 2 || held.intersect?(row["requires"])
end
system({"HOLD"=>held.join(",")},RbConfig.ruby,"#{__dir__}/notify52.rb",root,exception:true)
unless held.intersect?(%w[generated_lookup stable_boolean no_prepend])
  deps.values.flatten.uniq.each do |field|
    next if held.include?(field)
    base.sub!("  def #{field}: () -> untyped", "  def #{field}: () -> untyped\n  def #{field}?: () -> bool") or raise
  end
end
File.write("#{root}/sig/sigfactory/user.rbs",base)
File.write("#{root}/notify-owners53.json", JSON.pretty_generate(proof.merge("held"=>held,"user"=> Digest::SHA256.file(src).hexdigest)))
