require "json"
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
pins = {
  "comment"=>"0518a5308eb68d3dffe97da2f89ec2c7ded4f0c26e1da233d365bda6dfe7da5a",
  "message"=>"bbf759e9663879005be67bb751dbdec9bf5dc12ca796e52b72bdcd82403437b9",
  "mod_mail_message"=>"0a54150085fd508c7008c7bdb3d293cb6e849767d936efec0bbfad66134d4e4c"
}
rows = []
pins.each do |key,h|
  job = "notify_#{key}_job"
  owner = "::" + key.split("_").map(&:capitalize).join
  file = "#{root}/app/jobs/#{job}.rb"
  raise unless Digest::SHA256.file(file).hexdigest == h
  src = "tmp/pre-notify52/#{job}.rbs"
  text = File.read(src)
  input = ["closed_perform", "gid", key]
  helper = input + %w[closed_helpers standard_associations]
  output = %w[standard_array_each stable_rest no_nonlocal_exit]
  unless held.intersect?(input)
    text.sub!("(*untyped #{key}s)", "(*#{owner} #{key}s)") or raise
    unless held.intersect?(helper)
      text.gsub!(/untyped #{key}\b/, "#{owner} #{key}")
      text.gsub!(/untyped (user|recipient)\b/) { "::User #{$1}" }
    end
  end
  unless held.intersect?(input + output)
    text.sub!(/^(  def perform: .* -> )untyped$/) { $1 + "::Array[#{owner}]" } or raise
  end
  if key == "comment" && !held.intersect?(helper + output + %w[standard_set standard_filter persisted_bool unique_rescue])
    {"notify_once"=>"bool","users_following_thread"=>"::Set[::User]",
     "deliver_reply_notifications"=>"::Array[::User]","deliver_mention_notifications"=>"::Array[::User]",
     "deliver_comment_notifications"=>"::Array[::User]"}.each do |name,type|
      text.sub!(/^(  def #{name}: .* -> ).*$/) { $1 + type } or raise
    end
  end
  rows << {job:,owner:,input:,helper:,output:,held:,source:h,signature:Digest::SHA256.file(src).hexdigest}
  File.write("#{root}/sig/sigfactory/#{job}.rbs",text)
end
File.write("#{root}/notify52-proof.json", JSON.pretty_generate(rows))
