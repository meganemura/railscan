# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,source,target,*files = ARGV
reports = files.map { JSON.parse(File.read(_1)).last }
raise unless reports.size == 2 && reports.all? { _1["entries"].empty? && _1["lost"].empty? }
raise if File.exist?(target)
FileUtils.cp_r(source,target)
rows = Inventory.measure(app,"#{source}/sig")
proof = rows.filter_map do |r|
  next unless r[:decl]&.end_with?("-> untyped")
  body = r[:node].body
  next unless Prism::StatementsNode === body && body.body.one? && Prism::CallNode === body.body.first
  trace = []
  generic = false
  result = lambda do |node|
    case node
    when Prism::StringNode then "::String"
    when Prism::IntegerNode then "::Integer"
    when Prism::LocalVariableReadNode
      if r[:params] == [node.name.to_s] && r[:node].parameters.requireds.one?
        generic = true
        "Input"
      end
    when Prism::CallNode
      next if node.safe_navigation?
      data = reports.map do |report|
        next unless report.dig("sources",r[:path]) == r[:sha]
        loc = node.location
        finish = if report["reader"] == "Sigfactory::ScarpProject" && Prism::BlockNode === node.block
                   node.closing_loc || node.arguments&.location || node.message_loc
                 else
                   loc
                 end
        key = [r[:path],{"line"=>loc.start_line,"column"=>loc.start_character_column},
               {"line"=>finish.end_line,"column"=>finish.end_character_column},node.name.to_s]
        hits = report["calls"].zip(report["expressions"]).select { _1.first.first == key }
        hits.first if hits.one? && hits.first.first[1] == "typed"
      end
      next if data.any?(&:nil?)
      trace << data
      if node.block
        next unless data.all? { _1.first.last == ["::ActiveRecord::Scoping::Default::ClassMethods#unscoped"] }
        block = node.block
        next unless Prism::BlockNode === block && !block.parameters && Prism::StatementsNode === block.body && block.body.body.one?
        result.call(block.body.body.first)
      else
        types = data.map { _1.last[1] }.uniq
        types.first if types.one? && data.all? { _1.last.first == "specified" } && Inventory.concrete?(types.first)
      end
    end
  end
  call = body.body.first
  anchor = call
  anchor = anchor.receiver while Prism::CallNode === anchor && ![:all,:unscoped].include?(anchor.name)
  next unless Prism::CallNode === anchor && Prism::ConstantReadNode === anchor.receiver
  value = result.call(call)
  next unless value
  decl = r[:decl].delete_suffix("untyped")+value
  if generic
    arg = r[:params].first
    next unless decl.sub!(": (untyped #{arg})",": [Input] (Input #{arg})")
  end
  file = "#{target}/sig/#{r[:file]}"
  text = File.read(file)
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],decl)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  r.slice(:key,:path,:site,:sha,:decl,:body).merge(trace:,result:decl)
end
p proof.map { _1[:result] }
p [Inventory.summary(rows),Inventory.summary(Inventory.measure(app,"#{target}/sig"))]
File.write("#{target}/results.json",JSON.pretty_generate({verified:false,proof:,
  requires:"standard block forwarding on normal completion without nonlocal exits; original model-specific binding stable"}))
