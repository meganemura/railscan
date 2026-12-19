require "digest"
require "json"
root = ARGV.fetch(0)
file = "app/controllers/users_controller.rb"
src = File.read("#{root}/#{file}")
pin = Digest::SHA256.hexdigest(src)
raise unless pin == "612f45a8c4c3ac719914f94f3a73189347e0418331ef16fe624cdc234ae92f65"
deps = %w[callback_order only_action_entry performed_halts standard_user_finders no_showing_user_write stable_lookup]
held = ENV.fetch("HOLD","").split(",")
raise unless File.read("#{root}/sig/sigfactory/users_controller.rbs").lines.grep(/^  @showing_user:/) == ["  @showing_user: ::User | nil\n"]
offsets = src.lines.each_with_index.filter_map do |line,i|
  next unless [139,159].include?(i+1)
  src.lines.take(i).join.bytesize + line.byteindex("@showing_user")
end
held << "user_input" if held.intersect?(deps)
ENV["HOLD"] = held.join(",")
load File.join(__dir__,"cache68.rb")
rows = held.intersect?(deps) ? [] : offsets.map { |o| "#{o}\t@showing_user\tnonnull:::User" }
File.write("#{root}/standing.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/standing-proof.json",JSON.pretty_generate({pin:,deps:,held:,rows:}))
File.write("#{root}/prestanding.tsv",File.read("tmp/pre-standing70.tsv"))
ARGV.replace([root,"prestanding","standing"])
load File.join(__dir__,"merge_sites.rb")
