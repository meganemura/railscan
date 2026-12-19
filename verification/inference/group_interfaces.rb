# frozen_string_literal: true
require "fileutils"
require_relative "relation_states"
require File.expand_path("verification/derive/inventory")

app,audit,attrs,source,out = ARGV
Dir.mkdir(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
FileUtils.cp("#{source}/../contexts.json",out)
baseline = JSON.parse(File.read(audit)).first
states = RelationStates.new(app,baseline,attrs).evaluate
models = JSON.parse(File.read("#{app}/.sigfactory/facts.json")).fetch("models").to_h { [_1.fetch("name"),_1] }
index = Inventory.index(source)
registrations = JSON.parse(File.read(attrs))
proof = []
definitions = []
patches = Hash.new { |h,k| h[k] = [] }
states.select { _1[:state] == :grouped && _1[:type] }.group_by { _1.values_at(:model,:group) }.each do |(model,key),items|
  next unless key.match?(/\A[a-z_]\w*\z/)
  api = index[["::#{model}",:singleton,:group]]
  next unless api.one?
  file,member = api.first
  next unless member.overloads.one? && member.overloads.first.method_type.type.return_type.to_s == "untyped"
  column = models.fetch(model).fetch("attributes").find { _1["name"] == key }
  next unless column && column.fetch("type") == "ActiveRecord::Enum::EnumType" && !column["null"]
  next unless column["writes"] && Inventory.concrete?(column["writes"])
  methods = Hash.new { |h,k| h[k] = {} }
  items.each do |item|
    name = item[:site].last
    attr = item[:trace].find { _1.is_a?(Hash) && _1["adapter"] }
    next unless name == "count" || attr && attr["column"].match?(/\A[a-z_]\w*\z/)
    args = name == "count" ? "" : ":#{attr['column']}"
    type = item.fetch(:type)
    raise if methods[name][args] && methods[name][args] != type
    methods[name][args] = type
  end
  next if methods.empty?
  interface = "::_Grouped#{Digest::SHA256.hexdigest([model,key].join('/'))[0,12]}"
  # A partial interface can hide legal calls at other locations. Lift the
  # same model's column operations into grouped results, including nullable
  # extrema and COUNT(column). Do not reuse an ungrouped return signature.
  keys = "(#{column.fetch('reads')})"
  fields = models.fetch(model).fetch("attributes").select { _1["name"].match?(/\A[a-z_]\w*\z/) }
  fields.each do |field|
    name = field.fetch("name")
    methods["count"][":#{name}"] = "::Hash[#{keys}, ::Integer]"
    registration = registrations.find { _1["model"] == model && _1["column"] == name && _1["tag"] == "integer" }
    if registration
      raise unless Digest::SHA256.file("#{app}/#{registration['path']}").hexdigest == registration["sha"]
      value = "::#{registration.fetch('reads')}"
      methods["sum"][":#{name}"] = "::Hash[#{keys}, #{value}]"
    else
      value = field["reads"]
    end
    next unless value && Inventory.concrete?(value)
    %w[minimum maximum].each do |operation|
      methods[operation][":#{name}"] ||= "::Hash[#{keys}, (#{value})?]"
    end
  end
  text = "interface #{interface}\n"
  # Restrict filtering to the non-null enum's scalar predicate domain.
  predicates = fields.filter_map do |field|
    writes = field["writes"]
    next unless writes && Inventory.concrete?(writes)
    "(#{field['name']}: (#{writes})?) -> #{interface}"
  end
  text << "  def where: " << predicates.join("\n           | ") << "\n"

  lifted = []
  if ENV["PRESERVE_GROUP"] == "1"
    relation = "::#{model}::ActiveRecord_Relation"
    %i[order reorder limit offset reverse_order].each do |selector|
      originals = index[[relation,:instance,selector]]
      next unless originals.one?
      alternatives = originals.first.last.overloads.map(&:method_type)
      next unless alternatives.all? { _1.type.return_type.to_s == relation && !_1.block }
      signatures = alternatives.map do |mt|
        source = mt.location.source.dup
        loc = mt.type.return_type.location
        source[(loc.start_pos-mt.location.start_pos)...(loc.end_pos-mt.location.start_pos)] = interface
        source
      end
      text << "  def #{selector}: " << signatures.join("\n           | ") << "\n"
      lifted << originals.first.last.location.source
    end
  end
  methods.sort.each do |name,clauses|
    text << "  def #{name}: " << clauses.sort.map { |args,type| "(#{args}) -> #{type}" }.join("\n           | ") << "\n"
  end
  text << "end\n"
  RBS::Parser.parse_signature(text)
  definitions << text
  signature = "(:#{key}) -> #{interface}"
  patches[file] << [member.overloads.first.method_type.location.start_pos,signature]
  proof << {model:,key:,column:,items:,lifted:,fields:,registrations:registrations.select { _1["model"] == model },signature:,interface:,previous:member.location.source}
end
patches.each do |file,edits|
  path = "#{dest}/#{file}"
  text = File.read(path)
  edits.group_by(&:first).sort.reverse_each do |pos,clauses|
    text.insert(pos,clauses.map(&:last).sort.join("\n                | ")+"\n                | ")
  end
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.open("#{dest}/conditional_groups.rbs","wx") { _1.write(definitions.join("\n")) }
File.write("#{out}/groups.json",JSON.pretty_generate({verified:false,proof:,
  requires:["direct model group, no ambient scope or prior grouping, no block or aggregation override",
            "valid non-null enum, ordinary synchronous accumulation, no custom projection, filtering preserves group key"],
  limitation:"partial interface for this source population; recheck every call and diagnostic; no rename decisions"}))
p proof.map { _1[:signature] }
