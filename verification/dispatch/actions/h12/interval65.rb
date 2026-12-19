require "digest"
require "json"
root = ARGV.fetch(0)
pins = {"app/helpers/interval_helper.rb"=>"908cb64989a9980ca23897f2ab76e73fc9e1f8402244f79c34e4231f1d769f5f",
        "app/models/flagged_commenters.rb"=>"4788221a0acfb7f2edd724a4469ff9c8ef2d08051ed24e33baa391668cb8f5f0"}
pins.each { |file,pin| raise unless Digest::SHA256.file("#{root}/#{file}").hexdigest == pin }
held = ENV.fetch("HOLD","").split(",")
targets = {h:"hour",d:"day",w:"day",m:"month",y:"year",fallback:"day"}
edges = targets.values.uniq.to_h do |name|
  owner = %w[hour day].include?(name) ? "Numeric" : "Integer"
  [name,{owner:,original:"#{name}s",deps:["lookup_Integer_#{name}", "body_#{owner}_#{name}", "visible_#{name}"]}]
end
rules = {
  record: %w[stable_parser frozen_values_or_no_writes placeholder_intact standard_strings],
  clock: %w[all_length_inputs_from_parser no_intervening_write standard_public_send duration_ago ordinary_clock],
  period: %w[standard_constructor no_period_write],
  cache: %w[standard_constructor current_duration_inputs no_cache_time_write]
}
edges.each_value { |edge| rules[:clock].concat(edge[:deps]) }
ok = rules.transform_values { |deps| !held.intersect?(deps) }
ok[:clock] &&= ok[:record]
ok[:period] &&= ok[:clock]
record = "{ param: ::String, dur: ::Integer, intv: ::String, human: ::String, placeholder: bool }"
time = "(::Time | ::ActiveSupport::TimeWithZone)"
helper = File.read("tmp/pre-interval65.rbs")
flags = File.read("tmp/pre-flags65.rbs")
def result(text,key,type)
  text.sub!(/(def #{Regexp.escape(key)}: .* -> )untyped$/) { $1 + type } or raise key
end
if ok[:record]
  result(helper,"time_interval",record)
  helper.sub!("PLACEHOLDER: untyped","PLACEHOLDER: #{record}")
end
if ok[:clock]
  helper.sub!("untyped length","#{record} length")
  result(helper,"self.interval_start",time)
end
result(flags,"period",time) if ok[:period]
if ok[:cache]
  flags.sub!("?untyped cache_time","?::ActiveSupport::Duration cache_time")
  result(flags,"cache_time","::ActiveSupport::Duration")
end
File.write("#{root}/sig/sigfactory/interval_helper.rbs", helper)
File.write("#{root}/sig/sigfactory/flagged_commenters.rbs", flags)
site = File.read("#{root}/#{pins.keys.first}").byteindex("public_send(")
dispatch = ok[:record] && !held.intersect?(%w[all_length_inputs_from_parser no_intervening_write standard_public_send])
edges.each_value do |edge|
  edge[:supported] = dispatch && !held.intersect?(edge[:deps])
end
proof = {pins:,held:,rules:,ok:,targets:,edges:,site:,receiver:"Integer",
         complete_under_conditions:edges.values.all? { |edge| edge[:supported] }}
File.write("#{root}/interval65-proof.json",JSON.pretty_generate(proof))
