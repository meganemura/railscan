require "json"
require "digest"
root = ARGV.fetch(0)
file = "app/controllers/mod/mails_controller.rb"
src = File.read("#{root}/#{file}")
pin = Digest::SHA256.hexdigest(src)
raise unless pin=="6e34f4756e157635f85e2dde00533e8bd6306f125bf825d3719dc0afc251f374"
held = ENV.fetch("HOLD","").split(",")
common = %w[stable_callbacks closed_actions no_intervening_write]
create = common + %w[new_mod_mail]
after = common + %w[set_mod_mail parse_runs no_nil_writer no_rescue]
both = after | create
rules = {23=>create,31=>after,52=>both,53=>both}
lines = rules.filter_map do |line,deps|
  next if held.intersect?(deps)
  offset = src.lines.take(line-1).join.bytesize + src.lines[line-1].byteindex("@mod_mail")
  "#{offset}\t@mod_mail\tnonnull:::ModMail"
end
model = File.read("tmp/pre-mail106.rbs")
controller = File.read("tmp/pre-mails106.rbs")
unless held.include?("permitted_update")
  model.sub!(/(  def update: .*?$)/) { $1+"\n            | ((::ActionController::Parameters & ::_AllowedParameters) attributes) -> bool?" } or raise
end
unless held.include?("collection_writer")
  {"comment_references"=>"Comment","story_references"=>"Story","recipients"=>"User"}.each do |name,owner|
    type = "::#{owner}::ActiveRecord_Relation"
    model.sub!(/(  def #{name}=: .*?$)/) { $1+"\n            | (#{type}) -> (#{type} | ::Array[::#{owner}] | nil)" } or raise
  end
end
unless held.intersect?(%w[standard_where relation_rhs])
  controller.sub!(/(def parse_references_and_recipients: .* -> )untyped$/) { $1+"::Story::ActiveRecord_Relation" } or raise
end
File.write("#{root}/sig/sigfactory/mod_mail.rbs",model)
File.write("#{root}/sig/sigfactory/mod/mails_controller.rbs",controller)
File.write("#{root}/mail106-proof.json",JSON.pretty_generate({pin:,rules:,held:,lines:,open:[12,51]}))
File.write("#{root}/mail.tsv",[file,*lines].join("\n")+"\n\n"+src)
File.write("#{root}/premail.tsv",File.read("tmp/pre-mail106.tsv"))
ARGV.replace([root,"premail","mail"])
load File.join(__dir__,"merge_sites.rb")
