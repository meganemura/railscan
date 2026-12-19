# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,summary,protocols,source,out,catalog = ARGV
Dir.mkdir(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
FileUtils.cp("#{source}/../contexts.json",out)
models = JSON.parse(File.read("#{app}/.sigfactory/facts.json"))["models"].to_h { [_1["name"],_1] }
index = Inventory.index(source)
interfaces = JSON.parse(File.read(protocols))
evidence = []
group_catalog = JSON.parse(File.read(catalog || "#{source}/../groups.json")).fetch("proof")
plain = {}
edits = Hash.new { |h,k| h[k] = [] }
JSON.parse(File.read(summary)).fetch("proof").each do |row|
  next unless row["state"] == "plain" && row["type"]
  site = row.fetch("site")
  next unless Digest::SHA256.file("#{app}/#{site.first}").hexdigest == row["sha"]
  info = interfaces.fetch("ledger").find { _1["steps"] == row["chain"] }
  next unless info
  query = Prism.parse(row["trace"].first.last).value.statements.body.first
  next unless Prism::CallNode === query && query.name == :where && !query.block && !query.safe_navigation?
  next unless Prism::ConstantReadNode === query.receiver || Prism::ConstantPathNode === query.receiver
  model = query.receiver.slice.delete_prefix("::")
  owner = "::#{model}"
  prior = "#{owner}::ActiveRecord_Relation"
  next unless row["trace"][1] == [["#{owner}.where"],prior]
  args = query.arguments&.arguments
  next unless args&.one? && Prism::KeywordHashNode === args.first && args.first.elements.one?
  pair = args.first.elements.first
  next unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key && Prism::SymbolNode === pair.value
  key,value = [pair.key,pair.value].map(&:unescaped)
  next unless [key,value].all? { _1.match?(/\A[a-z_]\w*\z/) }
  enum = models.fetch(model).fetch("enums").find { _1["attribute"] == key && _1["values"].include?(value) }
  next unless enum
  api = index[[owner,:singleton,:where]]
  next unless api.one?
  file,member = api.first
  next unless member.overloads.any? do |o|
    f = o.method_type.type
    f.return_type.to_s == prior && f.optional_keywords[key.to_sym]&.type&.to_s&.split(" | ")&.include?(":#{value}")
  end
  contract = interfaces["interfaces"].fetch(info.fetch("contract"))
  # Keep the protocol for type argument inference and the nominal relation
  # for its full API. The final interface refines direct aggregate lookups.
  group = group_catalog.find { _1["model"] == model && _1["key"] == key }
  clauses = Hash.new { |h,k| h[k] = [] }
  group&.fetch("items")&.each do |item|
    result = RBS::Parser.parse_type(item.fetch("type"))
    next unless result.name.to_s == "::Hash" && result.args.size == 2
    op = item.fetch("site").last
    attr = item["trace"].find { _1.is_a?(Hash) && _1["adapter"] }
    next unless op == "count" || attr
    arg = op == "count" ? "" : ":#{attr.fetch('column')}"
    clauses[op] << "(#{arg}) -> #{result.args.last}"
  end
  if clauses.key?("count")
    models.fetch(model).fetch("attributes").each do |field|
      name = field.fetch("name")
      clauses["count"] << "(:#{name}) -> ::Integer" if name.match?(/\A[a-z_]\w*\z/)
    end
  end
  parts = ["#{contract}[#{row['type']}]",prior]
  unless clauses.empty?
    label = "::_Fresh#{Digest::SHA256.hexdigest([model,key].join('/'))[0,12]}"
    plain[label] = clauses.sort.map do |op,list|
      candidates = index[[prior,:instance,op.to_sym]]
      raise "missing aggregate API" unless candidates.one?
      fallback = candidates.first.last.overloads.map { _1.method_type.location.source }
      "  def #{op}: " + (list.uniq.sort + fallback).uniq.join("\n           | ")
    end
    parts << label
  end
  signature = "(#{key}: :#{value}) -> (#{parts.join(' & ')})"
  edits[file] << [member.overloads.first.method_type.location.start_pos,signature]
  evidence << {row:,contract:,signature:,enum:,prior:}
end
edits.each do |file,patches|
  path = "#{dest}/#{file}"
  text = File.read(path)
  patches.group_by(&:first).sort.reverse_each do |pos,items|
    signatures = items.map(&:last).uniq
    raise "combine conflicting obligations before specialization" if signatures.map { _1.split(" -> ").first }.uniq.size != signatures.size
    text.insert(pos,signatures.join("\n                | ")+"\n                | ")
  end
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.open("#{dest}/conditional_fresh.rbs","wx") do |f|
  plain.each { |name,lines| f.puts "interface #{name}",*lines,"end" }
end
File.open("#{out}/filters.json","wx") { _1.write(JSON.pretty_generate({verified:false,plain:,evidence:,
  requires:"direct scalar enum predicate on a fresh ungrouped non-null-scope model, standard SQL, checked forwarding and adapter contracts"})) }
p evidence.map { _1[:signature] }
