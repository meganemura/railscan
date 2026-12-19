# frozen_string_literal: true
require_relative "inventory"
require_relative "data_owner"

def audit(file)
  loader = RBS::EnvironmentLoader.new
  loader.add(library:"pathname") if File.read(file).include?("::Pathname")
  loader.add(library:"bigdecimal") if File.read(file).include?("::BigDecimal")
  loader.add(library:"net-http") if File.read(file).include?("::Net::HTTPSuccess")
  loader.add(path:Pathname(file))
  env = RBS::Environment.from_loader(loader).resolve_type_names
  builder = RBS::DefinitionBuilder.new(env:env)
  missing = []
  walk = lambda do |t|
    if t.respond_to?(:name) && RBS::TypeName === t.name && !env.type_name?(t.name.absolute!)
      missing << t.name.to_s
    end
    t.each_type { walk.call(_1) } if t.respond_to?(:each_type)
  end
  methods = {}
  failures = []
  RBS::Parser.parse_signature(File.read(file)).last.each do |d|
    k = d.name.absolute!
    d.members.each do |m|
      key = [k.to_s,m.kind,m.name]
      raise if methods.key?(key) || !m.overloads.one?
      mt = m.overloads.first.method_type
      walk.call(mt)
      methods[key] = mt.to_s
      mode = if RBS::AST::Declarations::Interface === d
        :build_interface
      elsif m.kind == :singleton
        :build_singleton
      else
        :build_instance
      end
      begin
        actual = builder.public_send(mode,k).methods[m.name]
        raise "owner" unless actual.defined_in == k
        raise "visibility" unless actual.accessibility == (m.visibility || :public)
        raise "type" unless actual.method_types.map(&:to_s) == [mt.to_s]
      rescue RBS::NoTypeFoundError
        failures << key
      end
    end
  end
  [methods,failures,missing.tally]
end

root,input,out = ARGV
Dir.mkdir(out)
before,errors, = audit(input)
sources = Inventory.sources(root)
DataOwner.bind(root,sources) if before.keys.any? { _1.first == "::Comment::Tokens" }
explicit = []
classes = RBS::Parser.parse_signature(File.read(input)).last.grep(RBS::AST::Declarations::Class).map { _1.name.to_s }
parents = before.keys.filter_map do |owner,kind,name|
  next unless owner.delete_prefix("::").include?("::")
  parent = owner.split("::")[1]
  raise unless owner.split("::").size == 3
  matches = sources.select { _1[:key] == [owner,kind,name] }
  raise unless matches.one?
  r = matches.first
  if classes.include?("::#{parent}")
    if r[:data_owner]
      explicit << [parent,owner,r[:path],r[:sha],r[:site],r[:data_owner]]
      next
    end
    ast = Prism.parse_file("#{root}/#{r[:path]}")
    outer = ast.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == parent }
    raise unless ast.success? && outer.one?
    inner = outer.first.body.body.grep(Prism::ClassNode).select { "::#{parent}::#{_1.constant_path.slice}" == owner }
    raise unless inner.one? && inner.first.body.body.grep(Prism::DefNode).any? { _1.location.start_offset == r[:site][1] }
    explicit << [parent,owner,r[:path],r[:sha],r[:site]]
    next
  end
  raise unless parent.match?(/\A[A-Z][a-z]+\z/)
  dir = "app/controllers/#{parent.downcase}"
  raise unless r[:path].start_with?("#{dir}/") && Dir.glob("#{root}/app/**/#{parent.downcase}.rb").empty?
  decl = Prism.parse_file("#{root}/#{r[:path]}").value.statements.body.grep(Prism::ClassNode)
  raise unless decl.one? && "::#{decl.first.constant_path.slice}" == owner
  [parent,dir,r[:path],r[:sha]]
end
raise if parents.empty?
declarations = parents.map(&:first).uniq.sort.map { "module ::#{_1}\nend\n" }.join
file = "#{out}/assembled.rbs"
File.write(file,declarations + File.read(input))
after,remaining,external = audit(file)
raise unless before == after && remaining.empty?
report = {source:Digest::SHA256.file(input).hexdigest,output:Digest::SHA256.file(file).hexdigest,
  premises:["Zeitwerk root","implicit namespace","default inflector","no external owner override"],
  explicit:explicit,witnesses:parents,errors_without_namespace:errors,errors_after:remaining,
  methods:after.size,missing_external:external}
File.write("#{out}/report.json",JSON.pretty_generate(report))
p [before.size,errors.size,remaining.size,external]
