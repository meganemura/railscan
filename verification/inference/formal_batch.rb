# frozen_string_literal: true

require_relative "formal_project"

# Closed generated family only. A transfer needs a direct implicit-self
# call and the standard Integer#abs contract. Any other actual is a gap.
module FormalBatch
  module_function

  def parse(source)
    Steep::Source.new_parser.parse(Parser::Source::Buffer.new("chain.rb", 1, source: source))
  end

  def dependencies(source, names)
    owner = parse(source)
    raise unless owner.type == :class && owner.children.first.children == [nil, :Chain]
    members = owner.children.last.children
    definitions = members.select { _1.type == :def }
    raise unless definitions.map { _1.children.first.to_s }.sort == (names + ["start"]).sort
    sample = parse("def f(value); (value ? value : 0).abs; end").children.last
    dependencies = names.to_h { [_1, []] }
    definitions.each do |definition|
      method, params, body = definition.children
      caller = method.to_s
      unless caller == "start"
        raise unless params.children.size == 1 && params.children.first.type == :arg &&
                     params.children.first.children == [:value]
      end
      statements = body.type == :begin ? body.children : [body]
      statements.each do |node|
        next if node.type == :lvar && node.children == [:value]
        raise unless node.type == :send && node.children.size == 3 && node.children.first.nil?
        _, name, arg = node.children
        deps = dependencies.fetch(name.to_s)
        if caller == "start" && arg.type == :int
          deps << :literal
        elsif caller != "start" && arg == sample && statements.one?
          deps << caller
        else
          deps << :gap
        end
      end
    end
    dependencies
  end

  # Fire a rule only when every occurrence has a proven input.
  # A cycle cannot manufacture evidence for itself.
  def solve(dependencies, seeds)
    consumers = Hash.new { |h, k| h[k] = [] }
    remaining = {}
    queue = []
    dependencies.each do |name, deps|
      remaining[name] = deps.length
      deps.each do |dep|
        if dep == :literal && seeds.include?(name)
          remaining[name] -= 1
        elsif dep.is_a?(String)
          consumers[dep] << name
        end
      end
      queue << name if !deps.empty? && remaining[name].zero?
    end
    queue.each do |name|
      consumers.fetch(name, []).each do |consumer|
        remaining[consumer] -= 1
        queue << consumer if remaining[consumer].zero?
      end
    end
    queue
  end

  def run(root, methods, snapshot, current)
    own = "#{root}/sig/own_results/results.rbs"
    original = File.binread(own)
    confirmed = false
    names = methods.map(&:name)
    deps = dependencies(File.read("#{root}/chain.rb"), names)
    initial = CombinedParameters.evaluate(current, methods, root)
    seeds = initial.select { _1.type == "::Integer" }.map(&:method)
    accepted = solve(deps, seeds)
    decisions = initial.select { accepted.include?(_1.method) }.map { _1.with(type: "::Integer", reason: nil) }
    raise unless decisions.size == accepted.size
    raise unless CombinedParameters.write(root, methods, decisions) == decisions
    slots = decisions.map { [_1.owner, _1.method, _1.parameter] }
    reader = FormalProject.new(root, slots, snapshot, consumers: names.map(&:to_sym))
    sources = {}
    after = CombinedParameters.evaluate(reader, methods, root, sources: sources).select(&:type)
    raise "changed decisions" unless decisions == after
    decisions.each do |decision|
      sites = sources.fetch(decision)
      raise unless sites.size == deps.fetch(decision.method).size && sites.all? { _1.last == "::Integer" }
    end
    confirmed = true
    { status: "confirmed" }
  ensure
    File.binwrite(own, original) if original && !confirmed
  end
end
