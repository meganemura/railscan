# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,source,target = ARGV
classes = JSON.parse(File.read("#{source}/data.json")).fetch("ledger").to_h { [_1["name"],_1["fields"]] }
reports = %w[scarp steep].map { JSON.parse(File.read("#{source}/#{_1}.json")).first }
raise unless reports.all? { _1["entries"].empty? }
positions = reports.map { |r| r["calls"].zip(r["expressions"]).group_by { _1.first.first } }
def edges_at(positions,path,node)
  l = node.location
  key = [path,{"line"=>l.start_line,"column"=>l.start_character_column},
         {"line"=>l.end_line,"column"=>l.end_character_column},node.name.to_s]
  positions.map do |index|
    hits = index[key]
    return unless hits&.one? && hits.first.first[1] == "typed"
    hits.first
  end
end
def updates(node)
  args = node.arguments&.arguments
  return {} unless args
  return unless args.one? && Prism::KeywordHashNode === args.first
  fields = {}
  args.first.elements.each do |pair|
    return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
    key = pair.key.unescaped
    return if fields.key?(key)
    fields[key] = pair.value
  end
  fields
end
raise if File.exist?(target)
FileUtils.cp_r(source,target)
rows = Inventory.measure(app,"#{source}/sig")
index = Inventory.index("#{source}/sig")
core = RBS::DefinitionBuilder.new(env:RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names)
namespaces = JSON.parse(File.read("#{app}/.sigfactory/facts.json")).fetch("namespaces").group_by { "::"+_1.fetch("name") }
proof = rows.filter_map do |r|
  next unless r[:decl]&.end_with?("-> untyped")
  body = r[:node].body
  next unless Prism::StatementsNode === body && body.body.one?
  node = body.body.first
  chain = []
  while Prism::CallNode === node && !node.block && !node.safe_navigation?
    chain << node
    node = node.receiver
  end
  next unless Prism::ConstantReadNode === node
  model = "::#{node.slice}"
  names = classes[model]
  next unless names && chain.length >= 2
  maker = chain.pop
  next unless [:new,:[]].include?(maker.name)
  ctor = edges_at(positions,r[:path],maker)
  next unless ctor && ctor.all? { _1.first.last == ["#{model}.#{maker.name}"] }
  state = updates(maker)
  unless state
    args = maker.arguments.arguments
    next unless args.size == names.size && args.none? { Prism::SplatNode === _1 || Prism::KeywordHashNode === _1 }
    state = names.zip(args).to_h
  end
  next unless names.sort == state.keys.sort
  trace = []
  while chain.last&.name == :with
    call = chain.pop
    changes = updates(call)
    via = edges_at(positions,r[:path],call)
    unless changes && (changes.keys - names).empty? && via && via.all? { _1.first.last == ["::Data#with"] }
      state = nil
      break
    end
    state.merge!(changes)
    trace << {via:,keys:changes.keys}
  end
  meta = r.slice(:key,:site,:path,:sha,:body,:decl).merge(model:,ctor:,trace:)
  next meta.merge(reason:"unknown update") unless state
  read = chain.pop
  next unless read && !read.arguments && state.key?(read.name.to_s)
  reader = edges_at(positions,r[:path],read)
  next unless reader && reader.all? { _1.first.last == ["#{model}##{read.name}"] }
  expr = state.fetch(read.name.to_s)
  meta.merge!(reader:,selected:[expr.location.start_offset,expr.slice])
  decl = r[:decl].delete_suffix("untyped")
  type = case expr
         when Prism::IntegerNode then "::Integer"
         when Prism::StringNode then "::String"
         when Prism::LocalVariableReadNode
           arg = expr.name.to_s
           if chain.empty? && r[:params] == [arg] && r[:node].parameters.requireds.one? &&
               decl.sub!(": (untyped #{arg})",": [Input] (Input #{arg})")
             "Input"
           end
         when Prism::CallNode
           via = edges_at(positions,r[:path],expr)
           meta[:value] = via
           types = via&.map { _1.last[1] }&.uniq
           types.first if types&.one? && types.first&.match?(/\A::[A-Z][\w:]*\z/)
         end
  next meta.merge(reason:"open value") unless type
  unless chain.empty?
    next unless chain.one? && !chain.first.arguments
    name = chain.first.name
    members = index[[type,:instance,name]]
    owner = type
    ancestry = []
    while members.empty? && namespaces[owner]&.one?
      fact = namespaces.fetch(owner).first
      break unless fact["superclass"] && !ancestry.include?(owner)
      ancestry << owner
      owner = "::#{fact.fetch('superclass')}"
      members = index[[owner,:instance,name]]
    end
    meta[:lookup] = [*ancestry,owner]
    methods = if members.one?
                members.first.last.overloads.map(&:method_type)
              elsif members.empty? && type == "::String"
                core.build_instance(RBS::TypeName.parse(type)).methods[name]&.method_types
              end
    next unless methods
    valid = methods.select { _1.type.respond_to?(:required_positionals) && _1.type.required_positionals.empty? && _1.type.required_keywords.empty? && !_1.block&.required }
    results = valid.map { _1.type.return_type.to_s }.uniq
    next unless results.one? && results.first.match?(/\A::[A-Z][\w:]*\z/)
    meta[:method] = [type,name,valid.map(&:to_s)]
    type = results.first
  end
  file = "#{target}/sig/#{r[:file]}"
  text = File.read(file)
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],decl+type)
  RBS::Parser.parse_signature(text)
  File.write(file,text)
  meta.merge(result:decl+type)
end
p proof.map { _1[:result] || _1[:reason] }
p [Inventory.summary(rows),Inventory.summary(Inventory.measure(app,"#{target}/sig"))]
File.write("#{target}/sparse.json",JSON.pretty_generate({proof:,verified:false,
  requires:"stable native construction, member order, literal independent updates, exact lookup for terminal method and stable external contracts",
  revoke:"recompute on source, registration, class or signature change"}))
