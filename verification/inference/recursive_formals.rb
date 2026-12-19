# frozen_string_literal: true

require_relative "formal_project"
require_relative "result_graph"
require_relative "minimality"
require_relative "forward_frames"
require "scarp"

# Only compile direct forwarding of the first positional parameter,
# constants and branches on local variables. No method call contracts.
module RecursiveFormals
  module_function

  def equations(source, methods, sites)
    tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("chain.rb", 1, source: source))
    raise unless tree.type == :class && tree.children.first.children == [nil, :Chain]
    definitions = tree.children.last.children.select { _1.type == :def }
    names = methods.map(&:name)
    raise unless definitions.map { _1.children.first.to_s }.sort == ["start", *names].sort
    rows = names.to_h { [_1, Inference::Equation.new([], [], [])] }
    methods.each { |method| rows.fetch(method.name).gaps << :outside if method.open }
    definitions.each do |definition|
      name, params, body = definition.children
      raise unless params.children.all? { _1.type == :arg }
      first = params.children.first.children.first
      visit = lambda do |node|
        return unless node
        case node.type
        when :begin then node.children.each { visit.call(_1) }
        when :if
          raise unless node.children.first.type == :lvar
          node.children.drop(1).each { visit.call(_1) }
        when :lvar then nil
        when :send
          recv, called, arg, *rest = node.children
          raise unless !recv && arg && rest.all? { %i[true false].include?(_1.type) }
          row = rows.fetch(called.to_s)
          sites[called.to_s] << ["chain.rb", node.location.line]
          case arg.type
          when :str then row.values << "::String"
          when :int then row.values << "::Integer"
          when :lvar
            if name != :start && arg.children.first == first
              row.dependencies << name.to_s
            else
              row.gaps << node.location.line
            end
          else raise "unsupported argument"
          end
        else raise "unsupported statement"
        end
      end
      visit.call(body)
    end
    rows
  end
end

Dir.mktmpdir do |root|
  FileUtils.mkdir_p("#{root}/sig/own_results")
  File.write("#{root}/Steepfile", "target :app do\n disable_collection\n check 'chain.rb'\n signature 'sig'\nend\n")
  own = "#{root}/sig/own_results/results.rbs"
  initial = <<~RBS
    class ::Chain
      def start: (untyped) -> untyped
      private def visit: (untyped item) -> untyped
      private def carry: (untyped payload, untyped again) -> untyped
    end
  RBS
  methods = { "visit" => %w[item], "carry" => %w[payload again] }.map do |name, args|
    Sigfactory::Parameters::Method.new(owner: "::Chain", name:, callers: ["::Chain"], open: nil,
      parameters: args.map { Sigfactory::Facts::Parameter.new(kind: "req", name: _1) })
  end
  { string: 'carry("tea", true)', int: "carry(1, true)", external: "carry(other, true)",
    unreachable: 'carry("tea", false); visit(1)',
    union: 'carry("tea", true); visit(1)', open: 'carry("tea", true)',
    extra: 'carry("tea", true); visit(other)', seedless: "other" }.each do |label, entry|
    File.write(own, initial)
    source = <<~SRC
      class Chain
        def start(other) = (#{entry})
        private
        def visit(item) = carry(item, false)
        def carry(payload, again)
          visit(payload) if again
          payload
        end
      end
    SRC
    File.write("#{root}/chain.rb", source)
    candidates = label == :open ? [methods.first.with(open: "external"), methods.last] : methods
    current = -> { Sigfactory::Project.open(root) }
    baseline = CombinedParameters.settle(root, candidates, current.call, &current)
    prior = File.read(own)
    File.write(own, initial)
    sites = Hash.new { |h, k| h[k] = [] }
    graph = RecursiveFormals.equations(source, candidates, sites)
    answers = Inference::ResultGraph.new(graph).solve
    proof = Inference::Minimality.ranks(graph)
    claims = answers.select { |_, answer| answer.settled? }.transform_values(&:values)
    raise unless Inference::Minimality.valid?(graph, claims, proof)
    tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("chain.rb", 1, source: source))
    supported = ForwardFrames.check(tree, claims)
    raise [label, supported].inspect unless supported == (label != :unreachable)
    decisions = CombinedParameters.evaluate(current.call, candidates, root)
    proposed = decisions.filter_map do |row|
      next row if row.parameter == "again" && row.type
      next if row.parameter == "again"
      answer = answers.fetch(row.method)
      row.with(type: Sigfactory::Results.union(answer.values.to_a), reason: nil) if supported && answer.settled?
    end
    verified = []
    begin
      raise unless CombinedParameters.write(root, candidates, proposed) == proposed
      sources = {}
      verified = CombinedParameters.evaluate(current.call, candidates, root, sources: sources).select(&:type)
      raise [proposed, verified].inspect unless proposed == verified
      verified.each do |decision|
        observed = sources.fetch(decision).map { _1.take(2) }.sort
        raise observed.inspect unless observed == sites.fetch(decision.method).sort
      end
      claimed = verified.reject { _1.parameter == "again" }
      raise unless claimed.size == (%i[string int union].include?(label) ? 2 : 0)
      scope = Module.new
      scope.module_eval(source)
      visits = { "visit" => [], "carry" => [] }
      probe = Module.new do
        define_method(:visit) { |item| visits["visit"] << item.class; super(item) }
        define_method(:carry) { |item, flag| visits["carry"] << item.class; super(item, flag) }
      end
      scope::Chain.prepend(probe)
      scope::Chain.new.start(:outside)
      claimed.each do |decision|
        raise unless decision.type.split(" | ").sort == visits.fetch(decision.method).uniq.map { "::#{_1}" }.sort
      end
    ensure
      File.write(own, initial)
    end
    if label == :unreachable
      # Probe all nonempty subsets of the two precise input claims.
      # None is eligible unless the ordinary checker also reproduces it.
      exact = { "visit" => "::Integer", "carry" => "::Integer | ::String" }
      raise unless ForwardFrames.check(tree, exact.transform_values { _1.split(" | ").to_set })
      [%w[visit], %w[carry], %w[visit carry]].each do |subset|
        begin
          trial = decisions.filter_map do |row|
            next row if row.parameter == "again" && row.type
            row.with(type: exact.fetch(row.method), reason: nil) if subset.include?(row.method)
          end
          raise unless CombinedParameters.write(root, candidates, trial) == trial
          checked = CombinedParameters.decide(current.call, candidates, root)
          findings = current.call.diagnostics.map { |diagnostic, _| diagnostic.to_s }
          puts [:partial, subset, trial == checked, findings.size, findings.first.to_s[0, 160]].inspect
        ensure
          File.write(own, initial)
        end
      end
    end
    if %i[string seedless].include?(label)
      # A proposed fixed point may carry a phantom alternative around
      # the cycle indefinitely. Start the oracle from no hypotheses.
      inflated = decisions.map do |row|
        row.parameter == "again" ? row : row.with(type: "::Integer | ::String", reason: nil)
      end
      begin
        raise unless CombinedParameters.write(root, candidates, inflated) == inflated
        replay = CombinedParameters.decide(current.call, candidates, root)
        raise if inflated == proposed
        unsupported = graph.transform_values { Set["::Integer", "::String"] }
        raise if Inference::Minimality.valid?(graph, unsupported, proof)
        puts [:inflated, label, replay == inflated, replay.map(&:type)].inspect
      ensure
        File.write(own, initial)
      end
    end
    puts [label, baseline[:rounds], prior.scan(/::(?:Integer|String)/).size,
          proposed.map(&:type), verified.map(&:type)].inspect
  end
end
