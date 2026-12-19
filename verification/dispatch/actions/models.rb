require_relative "exits"

class ModelExit < Exits
  def initialize(models)
    super()
    @models = models
  end

  def visit(n)
    return super unless Prism::CallNode === n && Prism::ConstantReadNode === n.receiver &&
      !n.block && !n.safe_navigation? && (chain = @models[n.receiver.slice])
    type = "::#{n.receiver.slice}"
    args = n.arguments&.arguments || []
    if n.name == :where && args.one? && Prism::KeywordHashNode === args.first &&
       args.first.elements.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
      type = "::ActiveRecord::Relation[#{type}]"
    elsif n.name != :new || args.any?
      return super
    end
    inspect_nested(n)
    value(n,type,chain + ["ActiveRecord/#{n.name}"])
  end
end

root,out = ARGV
files = Dir.glob("#{root}/app/models/**/*.rb").sort
classes = files.flat_map do |file|
  src = File.binread(file)
  parsed = Prism.parse(src)
  raise file unless parsed.success?
  parsed.value.statements.body.grep(Prism::ClassNode).map do |c|
    [c.constant_path.slice,c.superclass&.slice,"#{file}@#{Digest::SHA256.hexdigest(src)}@#{c.location.start_offset}"]
  end
end
models = {"ActiveRecord::Base"=>[]}
loop do
  before = models.size
  classes.group_by(&:first).each do |name,defs|
    next unless defs.one? && (parent = models[defs.first[1]])
    models[name] = parent + [defs.first.last]
  end
  break if before == models.size
end
rows = JSON.parse(File.read("#{out}/report.json")).fetch("rows")
taken = JSON.parse(File.read("#{out}/joined.json")).select { _1["result"] }
counts = rows.map { _1.values_at("owner","name") }.tally
added = rows.filter_map do |r|
  next if r["unsupported"] || r["type"] || r["apis"].empty? || counts[r.values_at("owner","name")] != 1
  next if taken.any? { _1.values_at("path","sha","byte") == r.values_at("path","sha","byte") }
  src = File.binread(File.join(root,r["path"]))
  raise unless Digest::SHA256.hexdigest(src) == r["sha"]
  node = Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  plan = ModelExit.new(models).result(node)
  next unless plan[:type]
  raise if ModelExit.new({}).result(node)[:type]
  decl = "def #{node.name}: () ?{ (?) -> untyped } -> (#{plan[:type]})"
  RBS::Parser.parse_signature("class Example\n  #{decl}\nend\n")
  puts "#{r['owner']} #{decl}"
  r.slice("path","sha","byte","owner","name").merge(plan:,decl:,accepted:false,
    premises:["standard ActiveRecord new and nonempty keyword where","top level constants as indexed",
      "Relation generic over record","inherit report.json premises","rebuild on model/controller/boot changes"])
end
File.write("#{out}/model-exits.json",JSON.pretty_generate(added))
