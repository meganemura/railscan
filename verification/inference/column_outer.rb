# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,source,target,*reports = ARGV
raise if File.exist?(target)
FileUtils.cp_r(source,target)
audits = reports.map { JSON.parse(File.read(_1)).last }
raise unless audits.size == 2 && audits.all? { _1["entries"].empty? && _1["lost"].empty? }
rows = Inventory.measure(app,"#{source}/sig")
proof = rows.filter_map do |r|
  next unless r[:decl]&.end_with?("-> untyped")
  body = r[:node].body
  next unless Prism::StatementsNode === body
  call = body.body.last
  next unless Prism::CallNode === call && [:size,:length,:empty?].include?(call.name) && !call.block && !call.arguments && !call.safe_navigation?
  recv = call.receiver
  next unless Prism::CallNode === recv && recv.name == :pluck && !recv.block
  next if body.breadth_first_search { Prism::ReturnNode === _1 }
  edges = audits.map do |a|
    [recv,call].map do |node|
      l = node.location
      key = [r[:path],{"line"=>l.start_line,"column"=>l.start_character_column},
             {"line"=>l.end_line,"column"=>l.end_character_column},node.name.to_s]
      hits = a["calls"].zip(a["expressions"]).select { _1.first.first == key }
      raise unless hits.one? && hits.first.first[1] == "typed"
      hits.first
    end
  end
  next unless edges.all? { |inner,outer| inner.last[1].start_with?("::Array[") && outer.first.last == ["::Array##{call.name}"] }
  answers = edges.map { _1.last.last[1] }.uniq
  next unless answers.one? && %w[::Integer bool].include?(answers.first)
  file = "#{target}/sig/#{r[:file]}"
  text = File.read(file)
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],r[:decl].delete_suffix("untyped")+answers.first)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  r.slice(:key,:site,:path,:sha,:decl,:body).merge(edges:,result:answers.first)
end
p proof.map { _1.values_at(:key,:result) }
p Inventory.summary(Inventory.measure(app,"#{target}/sig"))
File.write("#{target}/outer.json",JSON.pretty_generate({verified:false,proof:,
  assumes:"normal completion of standard Array observations independent of element type, stable call targets, no early completion"}))
