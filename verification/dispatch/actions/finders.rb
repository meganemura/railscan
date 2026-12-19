require_relative "selection"

class Finder < Selection
  def initialize(models,off)
    super(off:off)
    @models = models
  end

  def visit(n)
    return super unless Prism::CallNode === n && !n.block && !n.safe_navigation?
    args = n.arguments&.arguments || []
    recv = n.receiver
    calls = [n.name]
    case n.name
    when :find_by,:find_by!,:find_or_initialize_by
      return super unless args.one? && Prism::KeywordHashNode === args.first
      if Prism::CallNode === recv && recv.name == :preload && recv.arguments && !recv.block && !recv.safe_navigation?
        calls << :preload
        recv = recv.receiver
      end
    when :first
      return super unless args.empty? && Prism::CallNode === recv && recv.name == :where &&
        !recv.block && !recv.safe_navigation? && recv.arguments&.arguments&.one? &&
        Prism::KeywordHashNode === recv.arguments.arguments.first
      calls << :where
      recv = recv.receiver
    else
      return super
    end
    return super unless Prism::ConstantReadNode === recv && (model = @models[recv.slice])
    return super if @off.intersect?(calls) || @off.include?(:model)
    inspect_nested(n)
    deps = model + calls.map { "AR/#{_1}" }
    @trace << ["finder",n.location.start_offset,recv.slice,calls,
      {find_by:"nil on miss",first:"nil on miss",find_by!:"exception on miss",
       find_or_initialize_by:"initialize on miss"}.fetch(n.name)]
    result = value(n,"::#{recv.slice}",deps)
    result |= value(n,"nil",deps) if [:find_by,:first].include?(n.name)
    result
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
read = ->(name) { JSON.parse(File.read("#{out}/#{name}.json")) }
rows = read.call("report").fetch("rows")
old = read.call("impact")["base"].to_h.keys + read.call("routes")["added"].to_h.keys +
  read.call("memo")["added"].map { _1.values_at("owner","name") }
counts = rows.map { _1.values_at("owner","name") }.tally
added = rows.filter_map do |r|
  key = r.values_at("owner","name")
  next if old.include?(key) || counts[key] != 1 || r["unsupported"]
  src = File.binread("#{root}/#{r["path"]}")
  raise unless Digest::SHA256.hexdigest(src) == r["sha"]
  tree = Prism.parse(src).value
  node = tree.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset == r["byte"] }
  plan = Finder.new(models,[]).result(node)
  next unless plan[:type]
  raise if Finder.new(models,[:model]).result(node)[:type]
  callbacks = []
  tree.breadth_first_search do |x|
    if Prism::CallNode === x && x.name == :before_action && !x.receiver &&
       x.arguments&.arguments&.any? { |a| Prism::SymbolNode === a && a.unescaped == r["name"] }
      callbacks << [x.location.start_offset,x.slice]
    end
    false
  end
  off = [:find_by,:find_by!,:find_or_initialize_by,:first,:where,:preload].select do |contract|
    !Finder.new(models,[contract]).result(node)[:type]
  end
  decl = "class #{r['owner']}\n  def #{node.name}: () ?{ (?) -> untyped } -> (#{plan[:type]})\nend\n"
  r.slice("path","sha","byte","owner","name").merge(decl:,callbacks:,plan:,off:)
end
text = added.map { _1[:decl] }.join
RBS::Parser.parse_signature(text)
File.write("#{out}/finders.rbs",text)
File.write("#{out}/finders.json",JSON.pretty_generate({added:,accepted:false,
  assumptions:["indexed top-level model bindings and ordinary AR methods","no replacing scopes, select or custom projections",
    "nominal model only, no saved-state or column guarantee","registration does not guarantee callback execution","inherit original selection and report premises"]}))
p added.map { [_1["name"],_1[:plan][:type],_1[:callbacks].size,_1[:off]] }
