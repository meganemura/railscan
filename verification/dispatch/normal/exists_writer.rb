require "sigfactory"
require_relative "normal"

class ExistsExperiment < Sigfactory::CLI
  def definition(row)
    src = File.read(row.fetch("file"))
    raise unless Digest::SHA256.hexdigest(src) == row.fetch("sha")
    tree = Prism.parse(src)
    raise unless tree.success?
    tree.value.breadth_first_search do |n|
      n.is_a?(Prism::DefNode) && [n.location.start_offset,n.location.end_offset] == row.fetch("span")
    end or raise "definition disappeared"
  end

  def compare
    chain = JSON.parse(File.read("chain.json"))
    outer,inner = %w[caller callee].map { definition(chain.fetch(_1)) }
    name,model,assoc = chain.values_at("name","model","association")
    arg = outer.parameters.requireds.first.slice
    raise unless arg.match?(/\A[a-z_]\w*\z/) && outer.name.to_s == name && inner.name == outer.name
    raise unless outer.slice == "def self.#{name}(#{arg}) = #{model}.find_by!(#{arg}: #{arg}).#{name}"
    call = inner.body.body.fetch(0)
    pair = call.arguments.arguments.fetch(0).elements.fetch(0)
    raise unless pair.key.is_a?(Prism::SymbolNode) && pair.value.is_a?(Prism::StringNode)
    raise unless inner.slice == "def #{name} = #{assoc}.exists?(#{pair.slice})"
    required = Normal.dependencies("find_by!") - ["kernel_dispatch"] +
      %w[argument_effects constant_binding effective_instance exact_callee association_reader proxy_exists]
    derive = lambda do |evidence|
      type,gaps = Normal.solve(model,"find_by!",evidence.merge("kernel_dispatch"=>true))
      missing = required.reject { |p| evidence[p] == true }
      eq = Inference::Equation
      graph = {predicate:eq.new(["bool"],[],missing | gaps),caller:eq.new([],[:predicate],type == model ? [] : ["receiver"])}
      result = Inference::ResultGraph.new(graph).solve.fetch(:caller)
      result.values.first if result.settled?
    end
    assumed = required.to_h { [_1,true] }
    raise unless derive.call(assumed) == "bool" && !derive.call({})
    withdrawn = required.to_h do |p|
      raise if derive.call(assumed.except(p))
      [p,"untyped"]
    end

    project = Sigfactory::Project.open(Dir.pwd)
    declared,facts = declared_facts(project)
    base = @workspace.decisions(@workspace.results_key(facts,project.checked_files)) or raise "stale"
    sources = outlines(project,facts)
    old,new_files = [nil,derive.call(assumed)].map do |result|
      methods = base.methods.map do |m|
        next m unless m.owner == "::"+chain.fetch("owner") && m.singleton && m.name == name
        raise if m.type
        m.with(type:result,pure:false,reason:result ? nil : m.reason)
      end
      Sigfactory::Signatures.of(facts,declared,sources,@workspace.contracts,base.with(methods:methods),
        written:written(project,facts),calls:@workspace.module_calls(project.checked_files))
    end
    changed = new_files.keys.select { new_files[_1] != old.fetch(_1) }
    raise changed.inspect unless changed.one?
    file = changed.first
    before = File.read("sig/sigfactory/#{file}")
    raise unless before == old[file] && before.lines.grep(/def self\.#{Regexp.escape(name)}:/).one?
    expected = before.lines.map { |line| line.include?("def self.#{name}:") ? line.sub(/-> untyped$/, "-> bool") : line }.join
    raise unless expected == new_files[file]
    RBS::Parser.parse_signature(expected)
    Dir.mkdir("conditional") unless Dir.exist?("conditional")
    File.write("conditional/#{file}",expected)
    File.write("conditional/proof.json",JSON.pretty_generate(chain.merge(required:,withdrawn:,open:"untyped",conditional:"bool")))
    puts expected.lines.grep(/def self\.#{Regexp.escape(name)}:/)
  end
end
Dir.chdir(ARGV.fetch(0))
ExistsExperiment.new.compare
