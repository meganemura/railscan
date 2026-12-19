require "digest"
require "json"
root = ARGV.fetch(0)
file = "app/models/notification.rb"
src = File.read("#{root}/#{file}")
pin = Digest::SHA256.hexdigest(src)
raise unless pin == "663b6710a25e7840bc6b77cdc2a51a7cb60c5d65608c9f8f1bb2305c0af0bcb1"
held = ENV.fetch("HOLD","").split(",")
rbs = File.read("tmp/pre-read73/notification.rbs")
rules = {"user_wants_notification?"=>%w[ordinary_inbox_mentions], "is_high_quality?"=>%w[ordinary_compact_blank]}
common = %w[closed_should_display_comment closed_private_inputs standard_case_comment stable_methods stable_association]
rows = []
edges = []
rules.each do |name,deps|
  ok = !held.intersect?(deps)
  rbs.sub!("private def #{name}: () ?{ (?) -> untyped } -> untyped","private def #{name}: () ?{ (?) -> untyped } -> bool") or raise if ok
  offset = src.byteindex("notifiable",src.byteindex("def #{name}"))
  requires = common.dup
  requires << "no_write_during_preferences" if name=="is_high_quality?"
  valid = !held.intersect?(requires)
  edges << {name:,offset:,requires:,valid:,deps:,ok:}
  rows << "#{offset}\tguard:::Notification#notifiable:notifiable\t::Comment" if valid
end
File.write("#{root}/sig/sigfactory/notification.rbs",rbs)
File.write("#{root}/poly79-proof.json",JSON.pretty_generate({file:,pin:,held:,edges:}))
File.write("#{root}/poly.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/prepoly.tsv",File.read("tmp/pre-poly79.tsv"))
ARGV.replace([root,"prepoly","poly"])
load File.join(__dir__,"merge_sites.rb")
