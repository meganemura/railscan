# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
root,source = ARGV
data = JSON.parse(File.read("#{root}/storage.json"))
app = "#{root}/appcopy"
index = Inventory.index("#{source}/sig")
methods = Inventory.measure(app,"#{source}/sig")
extended = ENV["WRAPPERS"] == "1"
target = "#{root}/#{extended ? 'wrapped' : 'storage'}"
raise if File.exist?(target)
FileUtils.cp_r(source,target)
ledger = data.fetch("rows").map do |r|
  fact = r.fetch("fact")
  adapter = fact.fetch("adapter")
  next r.merge(reason:"wrapper") unless adapter == r["actual"] || (extended && adapter == r["inner"])
  next r.merge(reason:"owner") unless r["known"]
  key = ["::#{fact.fetch('model')}",:instance,r["selector"].to_sym]
  declarations = index[key]
  next r.merge(reason:"no unique declaration") unless declarations.one?
  file,member = declarations.first
  old = member.location.source
  next r.merge(reason:"existing declaration") unless old == "def #{r['selector']}: () -> untyped"
  db = r["sql"].downcase
  dependency = case r["serializer"]
               when "ActiveModel::Type::Integer"
                 "Rails integer" if db == "integer" && adapter.end_with?("::SQLite3Integer")
               when "ActiveModel::Type::ImmutableString"
                 "Rails string" if %w[varchar text].include?(db) && (%w[ActiveModel::Type::String ActiveRecord::Type::Text].include?(adapter) || fact["reads"] == "String")
               when "ActiveModel::Attributes::Normalization::NormalizedValueType"
                 "normalized string after cast" if extended && r["inner"] == "ActiveModel::Type::String" && db == "varchar"
               when "ActiveRecord::Enum::EnumType"
                 if extended && r["inner"] == "ActiveModel::Type::String" && db == "varchar" && r.fetch("enum").values.all?(String)
                   "enum mapped through string subtype"
                 end
               when "ActiveRecord::Type::Json"
                 "JSON encoded text" if extended && db == "json"
               when "ActiveRecord::Type::Serialized"
                 "serialized through text subtype" if extended && db == "text" && r["inner"] == "ActiveRecord::Type::Text"
               when adapter
                 hits = methods.select { _1[:key] == ["::#{adapter}",:instance,:serialize] && _1[:path] == r["file"] && _1[:site].first == r["line"] }
                 if hits.one? && hits.first[:sha] == fact["sha"] && db == "integer" && hits.first[:types]&.last == "::Integer | nil"
                   hits.first.slice(:key,:decl,:path,:sha,:site,:body)
                 end
               end
  next r.merge(reason:"no matching storage contract") unless dependency
  domain = db == "integer" ? "::Integer?" : "::String?"
  r.fetch("trials").each do |_,_,result|
    next if result.start_with?("raises ") || result == "NilClass"
    raise [key,result,domain].inspect unless Object.const_get(result) <= Object.const_get(domain.delete_suffix("?"))
  end
  text = File.read("#{target}/sig/#{file}")
  new_decl = old.delete_suffix("untyped")+domain
  raise unless text.scan(old).one? && text.sub!(old,new_decl)
  RBS::Parser.parse_signature(text)
  File.write("#{target}/sig/#{file}",text)
  r.merge(signature:file,old:,new_decl:,dependency:)
end
p ledger.map { _1[:reason] || _1[:new_decl].split.last }.tally
File.write("#{target}/storage.json",JSON.pretty_generate({verified:false,ledger:,rails:data["rails"],
  assumes:"standard Rails value_for_database using serializer or unchanged typed SQLite value. All external constructors meet field contracts; no bypassing writes or overrides",
  revoke:"invalidate on change to serializer, constructor, owner, adapter, schema, raw storage contract or upstream signature",
  raw:"all before_type_cast remain open; arbitrary original input can be retained"}))
