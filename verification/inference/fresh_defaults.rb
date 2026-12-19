# frozen_string_literal: true
require "fileutils"
require "digest"
require "json"
require "prism"
require "rbs"
raise unless ActiveRecord::Base.connection.pool.db_config.database == ":memory:"
ActiveRecord::Schema.verbose = false
load "db/schema.rb"
Rails.application.eager_load!
source,target = ARGV
raise if File.exist?(target)
FileUtils.cp_r(source,target)
evidence = JSON.parse(File.read("#{source}/fresh.json")).fetch("proof")
proof = evidence.filter_map do |entry|
  next unless entry["reason"] == "different field"
  text = File.read(entry["path"])
  raise unless Digest::SHA256.hexdigest(text) == entry["sha"]
  body = Prism.parse(entry["body"]).value.statements.body.first
  next unless Prism::CallNode === body && body.receiver.name == :new && !body.receiver.block &&
    Prism::ConstantReadNode === body.receiver.receiver
  assoc = body.receiver.arguments.arguments.first.elements.first
  next unless Prism::AssocNode === assoc && Prism::SymbolNode === assoc.key
  write = assoc.key.unescaped
  next unless body.name.to_s.end_with?("_before_type_cast")
  read = body.name.to_s.delete_suffix("_before_type_cast")
  model = body.receiver.receiver.slice.constantize
  next unless model < ActiveRecord::Base && model._initialize_callbacks.to_a.empty?
  model.define_attribute_methods
  methods = [body.name,"#{write}="].map { model.instance_method(_1).owner }
  next unless methods.all? { _1 == model.send(:generated_attribute_methods) }
  next unless model.instance_method(:initialize).owner == ActiveRecord::Core
  next unless read != write && [read,write].all? { model.columns_hash.key?(_1) && !model.attribute_aliases.key?(_1) }
  column = model.columns_hash.fetch(read)
  raw = model._default_attributes[read]
  next unless raw.class.name == "ActiveModel::Attribute::FromDatabase" && column.default_function.nil? &&
    raw.value_before_type_cast == column.default
  type = case column.default
         when nil then "nil"
         when String then "::String"
         when Integer then "::Integer"
         else next
         end
  old = entry["decl"]
  next unless old.end_with?("-> untyped")
  files = Dir["#{target}/sig/**/*.rbs"].select do |file|
    File.read(file).include?(old) && RBS::Parser.parse_signature(File.read(file)).last.any? do |decl|
      decl.respond_to?(:name) && decl.name.to_s == entry["key"].first && decl.members.any? { _1.location.source == old }
    end
  end
  raise unless files.one?
  file = files.first
  content = File.read(file)
  raise unless content.scan(old).one?
  content.sub!(old,old.delete_suffix("untyped")+type)
  RBS::Parser.parse_signature(content)
  File.write(file,content)
  {entry:,model:model.name,write:,read:,type:,default:column.default,nullable:column.null,
   owners:methods.map(&:name),raw:raw.class.name,initialize:model.instance_method(:initialize).owner.name}
end
File.write("#{target}/defaults.json",JSON.pretty_generate({verified:false,proof:,rails:Rails.version,
  assumes:"standard independent Rails column writes, stable raw schema default, no initialize hooks, overrides, aliasing, or side effects",
  revoke:"discard on schema, defaults, boot, method, callback or assignment changes"}))
p proof.map { _1.values_at(:model,:write,:read,:nullable,:type) }
