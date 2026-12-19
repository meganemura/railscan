require "json"
require "digest"
require "rbs"
base,out=ARGV
held=ENV.fetch("HOLD","").split(",")
file="sig/sigfactory/hotspot_doc.rbs"
sig=File.read("#{base}/hotspot_doc.rbs")
token=JSON.parse(File.read("#{out}/token-proof.json"))
token["pins"].each{|name,h|raise unless Digest::SHA256.file("#{out}/app/models/#{name}.rb").hexdigest==h}
held<<"token_fields" unless token.fetch("narrow")
held<<"float_weights" unless File.read("#{out}/sig/sigfactory/hotspot_term.rbs").include?("def self.weights: () ?{ (?) -> untyped } -> ::Hash[::String, ::Float]")
terms=%w[token_fields closed_initial_terms closed_json_writes no_alias_mutation json_codec]
matched=terms+%w[float_weights matching_implies_positive_count finite_weights closed_initial_matches standard_math]
values="(nil | bool | ::Integer | ::Float | ::Time | ::ActiveSupport::TimeWithZone | ::Array[::String] | ::Hash[::String, ::Float])"
rules={
  "self.min_logit"=>["::Float",%w[cache_key_exclusive fresh_cache normal_pick ungrouped_count standard_numeric]],
  "self.expire!"=>["::Integer",%w[batch_delete ordinary_counts]],
  "self.sync!"=>["bool",%w[standard_exists bool_bad standard_comparison]],
  "terms"=>["::Array[::String]",terms],
  "matched_terms"=>["::Hash[::String, ::Float]",matched],
  "row"=>["::Hash[::String, #{values}]",matched+%w[exact_schema full_attributes no_sql_aliases]]
}
rows=rules.map do |name,(type,deps)|
  deps=deps+%w[stable_lookup closed_entry]+[name]
  type+="?" if %w[terms matched_terms].include?(name)
  active=(held&deps).empty?
  old=sig.lines.grep(/^  def #{Regexp.escape(name)}: .* -> untyped$/)
  raise name unless old.one?
  sig=sig.sub(old.first,old.first.sub(/untyped$/,type)) if active
  {name:,type:,deps:,active:}
end
RBS::Parser.parse_signature(sig)
File.write("#{out}/#{file}",sig)
File.write("#{out}/json-flow.json",JSON.pretty_generate({rows:,held:,pins:token["pins"],verified:false}))
