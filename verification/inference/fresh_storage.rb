# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,source,storage,target = ARGV
reports = %w[scarp steep].map { JSON.parse(File.read("#{source}/#{_1}.json")).fetch(0) }
raise unless reports.all? { _1.fetch("entries").empty? }
ledger = JSON.parse(File.read(storage)).fetch("ledger")
FileUtils.mkdir(target)
FileUtils.cp_r("#{source}/sig",target)
FileUtils.cp("#{source}/contexts.json",target)
rows = Inventory.measure(app,"#{source}/sig")
def position(reports,path,node)
  loc = node.location
  reports.map do |report|
    # Scarp records a parenthesized call up to ")" before its block.
    finish = if report["reader"] == "Sigfactory::ScarpProject" && node.block && node.closing_loc
               node.closing_loc
             else
               loc
             end
    key = [path,{"line"=>loc.start_line,"column"=>loc.start_character_column},
           {"line"=>finish.end_line,"column"=>finish.end_character_column},node.name.to_s]
    hits = report["calls"].zip(report["expressions"]).select { |c,_| c.first == key }
    return unless hits.one? && hits.first.first[1] == "typed"
    hits.first
  end
end
proof = rows.filter_map do |r|
  next unless r[:decl]&.end_with?("-> untyped")
  body = r[:node].body
  next unless Prism::StatementsNode === body && body.body.one?
  read = body.body.first
  next unless Prism::CallNode === read && !read.arguments && !read.block
  match = /\A(\w+)_(before_type_cast|for_database)\z/.match(read.name.to_s)
  next unless match
  col,kind = match.captures
  create = read.receiver
  next unless Prism::CallNode === create && create.name == :new
  evidence = r.slice(:key,:path,:sha,:decl,:site,:body)
  next evidence.merge(reason:"block") if create.block && ENV["WRITER"] != "1"
  args = create.arguments&.arguments
  next evidence.merge(reason:"other arguments") unless args&.one? && Prism::KeywordHashNode === args.first && args.first.elements.one?
  field = args.first.elements.first
  next evidence.merge(reason:"different field") unless Prism::AssocNode === field && Prism::SymbolNode === field.key && field.key.unescaped == col
  edges = [create,read].map { position(reports,r[:path],_1) }
  next evidence.merge(reason:"dispatch") if edges.any?(&:nil?)
  receiver = edges.first.map { _1.first.last }.uniq
  next unless receiver.one? && receiver.first.one?
  model = receiver.first.first.delete_suffix(".new")
  next unless edges.last.all? { _1.first.last == ["#{model}##{read.name}"] }
  regs = ledger.select { _1.dig("fact","model") == model.delete_prefix("::") && _1.dig("fact","column") == col }
  next unless regs.one? && regs.first["known"]
  reg = regs.first
  value = field.value
  if create.block
    b = create.block
    next evidence.merge(reason:"complex block") unless Prism::BlockNode === b && Prism::BlockParametersNode === b.parameters &&
      b.parameters.parameters&.requireds&.one? && Prism::StatementsNode === b.body && b.body.body.one?
    param = b.parameters.parameters.requireds.first
    next unless Prism::RequiredParameterNode === param && b.parameters.slice == "|#{param.name}|"
    write = b.body.body.first
    next evidence.merge(reason:"untracked write") unless Prism::CallNode === write && write.name.to_s == "#{col}=" &&
      Prism::LocalVariableReadNode === write.receiver && write.receiver.name == param.name && write.arguments.arguments.one? && !write.block
    effect = position(reports,r[:path],write)
    next unless effect && effect.all? { _1.first.last == ["#{model}##{col}="] }
    edges << effect
    value = write.arguments.arguments.first
  end
  input = case value
          when Prism::IntegerNode then "::Integer"
          when Prism::StringNode then "::String"
          when Prism::NilNode then "nil"
          when Prism::CallNode
            values = position(reports,r[:path],value)
            if values && values.all? { _1.last.first == "specified" }
              edges << values
              types = values.map { _1.last[1] }.uniq
              types.first if types.one? && types.first.match?(/\A::\w+(::\w+)*\z/)
            end
          end
  next evidence.merge(reason:"unknown input") unless input
  output = if kind == "before_type_cast"
             input
           elsif reg["actual"] == "ActiveRecord::Type::Date" && input == "::Date"
             "::Date"
           elsif reg["actual"] == "ActiveRecord::AttributeMethods::TimeZoneConversion::TimeZoneConverter"
             {"::Time"=>"::ActiveSupport::TimeWithZone","nil"=>"nil"}[input]
           end
  next evidence.merge(reason:"contract") unless output
  file = "#{target}/sig/#{r[:file]}"
  text = File.read(file)
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],r[:decl].delete_suffix("untyped")+output)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  evidence.merge(reg:,edges:,input:,output:)
end
p proof.map { [_1[:key].last,_1[:output] || _1[:reason]] }
p [Inventory.summary(rows),Inventory.summary(Inventory.measure(app,"#{target}/sig"))]
File.write("#{target}/fresh.json",JSON.pretty_generate({verified:false,proof:,
  assumes:"ordinary Rails constructor and generated writer/reader, block runs once after assignment, no rewriting defaults, callbacks or intervening effects, stable timezone configuration, valid Time and Date",
  revoke:"discard on any dependency change including boot facts, call targets and input contracts"}))
