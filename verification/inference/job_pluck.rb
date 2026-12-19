# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")

app,source,attributes,out = ARGV
Dir.mkdir(out)
dest = "#{out}/sig"
FileUtils.cp_r(source,dest)
FileUtils.cp("#{source}/../contexts.json",out) if File.file?("#{source}/../contexts.json")
index = Inventory.index(source)
proof = []
edits = Hash.new { |h,k| h[k] = [] }
by_model = JSON.parse(File.read(attributes)).group_by { _1["model"] }
by_model.each do |model,facts|
  owner = "::#{model}::ActiveRecord_Relation"
  entries = index[[owner,:instance,:pluck]]
  next unless entries.one?
  file,member = entries.first
  clauses = facts.filter_map do |a|
    next unless a["nullable"] == false && a["tag"] == "integer"
    raise unless Digest::SHA256.file("#{app}/#{a['path']}").hexdigest == a["sha"]
    col = a.fetch("column")
    next unless col.match?(/\A[a-z_]\w*\z/)
    matches = member.overloads.select do |o|
      f = o.method_type.type
      next unless f.required_positionals.one? && f.return_type.to_s == "::Array[untyped]"
      t = f.required_positionals.first.type
      (t.is_a?(RBS::Types::Union) ? t.types : [t]).any? { _1.is_a?(RBS::Types::Literal) && _1.literal == col.to_sym }
    end
    next unless matches.one?
    clause = "(:#{col} column) -> ::Array[::#{a.fetch('reads')}]"
    proof << {owner:,clause:,fact:a,prior:matches.first.method_type.location.source}
    clause
  end
  next if clauses.empty?
  edits[file] << [member.overloads.first.method_type.location.start_pos,clauses.join("\n           | ")+"\n           | "]
end
unless ENV["PLUCK_ONLY"]
  models = JSON.parse(File.read("#{app}/.sigfactory/facts.json")).fetch("models").to_h { [_1["name"],_1] }
  grouped = Dir.glob("#{app}/{app,test}/**/*.rb").any? do |path|
    Prism.parse_file(path).value.breadth_first_search { |n| Prism::CallNode === n && [:group,:regroup].include?(n.name) }
  end
  index.each do |(owner,kind,name),entries|
    next unless kind == :instance && entries.one?
    file,member = entries.first
    if (match = /\A::(.+)::ActiveRecord_(?:Relation|Associations_CollectionProxy)\z/.match(owner))
      next if grouped || !%i[sum maximum minimum count].include?(name)
      next unless models.key?(match[1])
      clauses = []
      if name == :count
        next unless member.overloads.one? && member.overloads.first.method_type.type.return_type.to_s == "untyped"
        clauses << "() -> ::Integer"
        proof << {owner:,name:,clause:clauses.last,rule:"ungrouped SQL COUNT without a block"}
      else
        by_model.fetch(match[1],[]).each do |a|
          next unless a["tag"] == "integer" && !a["nullable"] && a["column"].match?(/\A[a-z_]\w*\z/)
          next unless Digest::SHA256.file("#{app}/#{a['path']}").hexdigest == a["sha"]
          next unless member.overloads.any? do |o|
            f = o.method_type.type
            f.return_type.to_s == "untyped" && f.required_positionals.one? &&
              f.required_positionals.first.type.to_s.split(" | ").include?(":#{a['column']}")
          end
          result = name == :sum ? "(::#{a['reads']} | 0)" : "::#{a['reads']}?"
          clauses << "(:#{a['column']} column) -> #{result}"
          proof << {owner:,name:,clause:clauses.last,fact:a,rule:name == :sum ? "null scope returns 0, SQL uses deserialize(sum || 0)" : "deserialize(nullable extremum)"}
        end
      end
      next if clauses.empty?
      edits[file] << [member.overloads.first.method_type.location.start_pos,clauses.join("\n           | ")+"\n           | "]
    elsif name.to_s.end_with?("_ids") && models.key?(owner.delete_prefix("::"))
      assocs = models.fetch(owner.delete_prefix("::"))["associations"].select { _1["collection"] && _1["ids"] == name.to_s }
      next unless assocs.one? && member.overloads.one?
      model = assocs.first["model"]
      pk = models.dig(model,"primary_key")
      attrs = by_model.fetch(model,[]).select { _1["column"] == pk && _1["nullable"] == false && _1["tag"] == "integer" }
      next unless attrs.one?
      loc = member.overloads.first.method_type.type.return_type.location
      next unless loc.source == "::Array[untyped]"
      type = "::Array[::#{attrs.first['reads']}]"
      proof << {owner:,name:,type:,association:assocs.first,fact:attrs.first,rule:"association ids from persisted members"}
      edits[file] << [loc.start_pos,type,loc.end_pos]
    end
  end
end
edits.each do |file,items|
  path = "#{dest}/#{file}"
  text = File.read(path)
  items.sort.reverse_each { |pos,body,stop| text[pos...(stop || pos)] = body }
  RBS::Parser.parse_signature(text)
  File.write(path,text)
end
File.write("#{out}/columns.json",JSON.pretty_generate({verified:false,proof:,
  requires:"model-specific fresh SQL pluck of unaliased non-null integer, registered deserialize, no loaded or projected records, standard synchronous execution, every aggregate ungrouped without injected scopes, association ids persisted and decoded under registered adapter"}))
p proof.map { _1[:name] || :pluck }.tally
