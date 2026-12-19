# frozen_string_literal: true

require "fileutils"
require File.expand_path("verification/derive/inventory")
root,source,exports,out = ARGV
raise if File.exist?(out)
index = Inventory.index(source)
facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
patches = Hash.new { |h,k| h[k] = [] }
extra = []
derived = {}
proof = []
propose = lambda do |key,type,why|
  raise if type.include?("untyped")
  entries = index[key]
  next unless entries&.one?
  file,m = entries.first
  next unless m.overloads.one?
  loc = m.overloads.first.method_type.type.return_type.location
  next unless loc.source == "untyped"
  raise if derived.key?(key) && derived[key] != type
  next if derived.key?(key)
  derived[key] = type
  proof << {key:,type:,why:,file:,sha:Digest::SHA256.file("#{source}/#{file}").hexdigest}
  patches[file] << [loc.start_pos,loc.end_pos,type]
end

JSON.parse(File.read(exports)).each do |e|
  next unless Digest::SHA256.file(File.join(root,e.fetch("file"))).hexdigest == e.fetch("sha")
  method = e.fetch("selector").to_sym
  target = "::#{e.fetch('target')}"
  kind = e.fetch("singleton") ? :singleton : :instance
  if e["owner"] == e["target"]
    propose.call([target,kind,method],e["type"],e)
  elsif kind == :instance
    propose.call(["::#{e.fetch('owner')}",kind,method],e["type"],e)
  elsif !index.key?([target,kind,method]) && e["rule"] == "rails.model.find_by"
    # A class-specific lookup contract must not specialize the shared module.
    extra << "class #{target}\n  def self.#{method}: (#{e.fetch('args').join(', ')}) ?{ (untyped) -> untyped } -> #{e['type']}\nend\n"
    proof << {key:[target,kind,method],type:e["type"],why:e}
  end
end

# Back-project a generated view's method only under unanimous boot-host
# evidence. Helper membership alone is conditional on stable dispatch.
index.keys.select { |o,k,_| o.end_with?("::_View") && k == :instance }.each do |key|
  owner,kind,method = key
  name = owner.delete_prefix("::").delete_suffix("::_View")
  views = facts.fetch("views").select { _1["helpers"].include?(name) }
  next if views.empty?
  sources = views.map do |v|
    if v["helper_methods"].any? { _1["name"] == method.to_s }
      [v.fetch("owner"),kind,method]
    else
      v["helpers"].map { ["::#{_1}",kind,method] }.find { index.key?(_1) }
    end
  end
  next if sources.any?(&:nil?)
  values = sources.map do |k|
    entries = index[k]
    next unless entries&.one? && entries.first.last.overloads.one?
    derived[k] || entries.first.last.overloads.first.method_type.type.return_type.to_s
  end
  next unless values.uniq.size == 1 && values.first && Inventory.concrete?(values.first)
  propose.call(key,values.first,{views:views.map { _1["owner"] },sources:})
end

propose.call(["::String",:instance,:begins_with?],"bool","standard starts_with? alias")
propose.call(["::Time",:singleton,:current],"(::Time | ::ActiveSupport::TimeWithZone)","standard Rails time zone")
propose.call(["::ActionCable::Channel::Streams",:instance,:stream_for],"::Concurrent::ThreadPoolExecutor?","same stream post domain and unsubscribe branch as channel")
unless ENV["NO_MACROS"]
  propose.call(["::ActiveModel::AttributeRegistration::ClassMethods",:instance,:attribute],"::Array[::Class]",
               "stock reset_default_attributes -> recursive schema reload -> subclasses.each, no override changing normal result")
  association_type = "::Hash[::Symbol, ::ActiveRecord::Reflection::AbstractReflection]"
  extra << "class ::ActiveRecord::Reflection::AbstractReflection\nend\n"
  models = facts["models"].map { "::#{_1['name']}" }
  index.keys.each do |key|
    owner,kind,method = key
    next unless [:has_many,:belongs_to,:has_one].include?(method)
    next unless (owner == "::ActiveRecord::Associations::ClassMethods" && kind == :instance) ||
                (models.include?(owner) && kind == :singleton)
    propose.call(key,association_type,"standard association builder returns assigned _reflections; symbol keys and AbstractReflection descendants")
  end
end

FileUtils.mkdir_p(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
patches.each do |file,list|
  text = File.read("#{dest}/#{file}")
  list.sort.reverse_each do |a,b,type|
    raise unless text[a...b] == "untyped"
    text[a...b] = type
  end
  RBS::Parser.parse_signature(text)
  File.write("#{dest}/#{file}",text)
end
RBS::Parser.parse_signature(extra.join)
File.open("#{dest}/conditional_expressions.rbs","wx") { _1.write(extra.join) }
FileUtils.cp("#{source}/../contexts.json",out)
File.write("#{out}/expressions.json",JSON.pretty_generate({verified:false,proof:,
  requires:["all upstream hypotheses","view owners complete and effective helper lookup unchanged",
            "normal results follow registered API semantics, including macro implementation details"],
  revoke:"invalidate if any API body, generated declaration, boot owner, inputs or contract changes"}))
p proof.size
