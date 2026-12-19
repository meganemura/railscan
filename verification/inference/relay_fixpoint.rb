# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,out,iteration = ARGV
source = "#{out}/#{iteration}"
target = "#{out}/#{Integer(iteration)+1}"
rows = Inventory.measure(app,"#{source}/sig")
reports = %w[scarp steep].map { JSON.parse(File.read("#{out}/#{_1}-#{iteration}.json")).fetch(0) }
raise unless reports.all? { _1.fetch("entries").empty? }
def resolve(reports,r,node)
  l = node.location
  pos = [r[:path],{"line"=>l.start_line,"column"=>l.start_character_column},
         {"line"=>l.end_line,"column"=>l.end_character_column},node.name.to_s]
  reports.map do |report|
    hits = report["calls"].zip(report["expressions"]).select { |c,_| c.first == pos }
    return unless hits.one? && hits.first.first[1] == "typed"
    hits.first
  end
end
contexts = File.file?("#{source}/contexts-proof.json")
ledger = contexts ? [] : JSON.parse(File.read("#{out}/0/fresh.json")).fetch("proof")
# A concrete return may be propagated only downstream of an earlier
# change. Include receiver calls such as relay(...).cents.
prior = Dir["#{source}/pass-*.json"].flat_map do |path|
  JSON.parse(File.read(path)).fetch("changes").map do |change|
    key = change.fetch("key")
    "#{key[0]}##{key[2]}"
  end
end
if contexts
  JSON.parse(File.read("#{source}/contexts-proof.json")).fetch("ledger").each do |entry|
    next unless entry["result"]
    klass,_,name = entry.fetch("key")
    prior << "#{klass}##{name}"
  end
end
proven = {}
changes = []
loop do
  n = changes.length
  rows.each do |r|
    next unless r[:decl]&.end_with?("-> untyped") && r[:key][1] == :instance
    name = "#{r[:key][0]}##{r[:key].last}"
    next if proven.key?(name)
    body = r[:node].body
    next unless Prism::StatementsNode === body && body.body.one?
    call = body.body.first
    next unless Prism::CallNode === call && !call.block && !call.safe_navigation?
    edges = resolve(reports,r,call)
    next unless edges
    arg = r[:params].first
    input = call.arguments&.arguments
    proof = nil
    via = []
    if arg && r[:params].one? && r[:decl].include?("(untyped #{arg})") && !r[:node].parameters.requireds.empty?
      seed = ledger.find { _1["sha"] == r[:sha] && _1["key"] == r[:key].map(&:to_s) && _1["reason"] == "unknown input" }
      if seed && call.name.to_s.end_with?("_before_type_cast") && !call.receiver.block
        pair = call.receiver.arguments.arguments.first.elements.first
        if Prism::LocalVariableReadNode === pair.value && pair.value.name.to_s == arg
          ctor = resolve(reports,r,call.receiver)
          proof = {seed:,ctor:} if ctor && ctor.all? { _1.first.last == ["::#{call.receiver.receiver.slice}.new"] }
        end
      elsif input&.one? && Prism::LocalVariableReadNode === input.first && input.first.name.to_s == arg
        origins = edges.map { _1.first.last }.uniq
        proof = {via:origins.first.first} if origins.size == 1 && origins.first&.size == 1 && origins.first.first && proven.key?(origins.first.first)
      end
    end
    if proof
      new_decl = r[:decl].sub(": (untyped #{arg})",": [Input] (Input #{arg})").delete_suffix("untyped")+"Input"
    elsif !prior.empty?
      cursor = call
      while Prism::CallNode === cursor
        candidates = resolve(reports,r,cursor)
        if candidates
          ids = candidates.map { _1.first.last }.uniq
          via << candidates if ids.size == 1 && ids.first&.size == 1 && ids.first.first && prior.include?(ids.first.first)
        end
        cursor = cursor.receiver
      end
      next if via.empty?
      vals = edges.map { _1.last[1] }.uniq
      next unless vals.one? && edges.all? { _1.last.first == "specified" } && Inventory.concrete?(vals.first)
      new_decl = r[:decl].delete_suffix("untyped")+vals.first
    else
      next
    end
    next if changes.any? { _1[:key] == r[:key] }
    proven[name] = proof if proof
    changes << r.slice(:key,:path,:sha,:decl,:site,:body,:file).merge(proof:,edges:,via:,new_decl:)
  end
  break if n == changes.size
end
p changes.map { _1[:new_decl] }
p Inventory.summary(rows)
exit if changes.empty?
raise if File.exist?(target)
FileUtils.cp_r(source,target)
changes.each do |change|
  file = "#{target}/sig/#{change[:file]}"
  text = File.read(file)
  raise unless text.scan(change[:decl]).one? && text.sub!(change[:decl],change[:new_decl])
  RBS::Parser.parse_signature(text)
  File.write(file,text)
end
File.write("#{target}/pass-#{iteration}.json",JSON.pretty_generate({verified:false,iteration:,changes:,
  assumes:"prior fresh construction conditions; raw assignment accepted without value replacement, stable virtual targets, ordinary positional dispatch including external calls"}))
