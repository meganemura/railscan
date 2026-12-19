# frozen_string_literal: true
def single(r)
  b = r[:node].body
  b.body.first if Prism::StatementsNode === b && b.body.one? && Prism::CallNode === b.body.first
end
def input(node,params,args)
  if Prism::LocalVariableReadNode === node
    index = params.index(node.name.to_s)
    args[index] if index
  else
    node
  end
end
def literal(node)
  case node
  when Prism::StringNode then "::String"
  when Prism::IntegerNode then "::Integer"
  when Prism::NilNode then "nil"
  when Prism::TrueNode,Prism::FalseNode then "bool"
  end
end
def update_result(expr,params,args,records,meta,app)
  update = expr.receiver
  return unless Prism::CallNode === update && update.name == :with && !update.block && !expr.arguments
  make = update.receiver
  return unless Prism::CallNode === make && make.name == :new && !make.block && Prism::ConstantReadNode === make.receiver
  registration = records.find { _1["name"] == "::#{make.receiver.slice}" }
  return unless registration && Digest::SHA256.file("#{app}/#{registration['source']}").hexdigest == registration["sha"]
  fields = registration["fields"]
  return unless fields.include?(expr.name.to_s) && make.arguments.arguments.size == fields.size
  return if make.arguments.arguments.any? { Prism::SplatNode === _1 || Prism::KeywordHashNode === _1 }
  kw = update.arguments&.arguments
  return unless kw&.one? && Prism::KeywordHashNode === kw.first && kw.first.elements.one?
  spread = kw.first.elements.first
  return unless Prism::AssocSplatNode === spread
  value = input(spread.value,params,args)
  return unless Prism::NilNode === value || Prism::HashNode === value
  patches = {}
  if Prism::HashNode === value
    value.elements.each do |pair|
      return unless Prism::AssocNode === pair && [Prism::SymbolNode,Prism::StringNode].include?(pair.key.class)
      key = pair.key.unescaped
      return if patches.key?(key) || !fields.include?(key)
      patches[key] = pair.value
    end
  end
  meta[:record] = {registration:,keys:patches.keys,field:expr.name}
  chosen = patches.fetch(expr.name.to_s) { input(make.arguments.arguments.fetch(fields.index(expr.name.to_s)),params,args) }
  literal(chosen)
end
def projection(expr,params,args,models,adapters,meta,app,only: nil)
  all = expr.receiver
  return unless Prism::CallNode === all && all.name == :all && !all.block && !all.arguments && Prism::ConstantReadNode === all.receiver
  model = models[all.receiver.slice]
  return unless model && expr.arguments&.arguments&.size.to_i >= 2
  columns = expr.arguments.arguments.map.with_index do |col,i|
    key = input(col,params,args)
    return unless Prism::SymbolNode === key
    field = model["attributes"].find { _1["name"] == key.unescaped }
    return unless field
    next {field:,shape_only:true} if only && i != only
    fact = adapters.find { _1["model"] == model["name"] && _1["column"] == field["name"] }
    if fact
      return unless field["type"] == fact["adapter"] && Digest::SHA256.file("#{app}/#{fact['path']}").hexdigest == fact["sha"]
    end
    type = fact ? "::#{fact.fetch('reads')}" : field["reads"]
    return unless type && Inventory.concrete?(type)
    {field:,fact:,type:field["null"] ? "(#{type})?" : type}
  end
  meta[:columns] = columns
  return columns.fetch(only).fetch(:type) if only
  "::Array[[#{columns.map { _1[:type] }.join(', ')}]]"
end
