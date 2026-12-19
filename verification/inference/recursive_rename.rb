# frozen_string_literal: true

# Only disposable, generated fixtures. Run from a tree with the combined
# parameter verifier. Token has no subclasses, initialization or hooks.
require_relative "formal_project"
require_relative "nominal_inputs"
require_relative "forward_frames"
require_relative "minimality"
require "open3"
require "json"
require "scarp"
require "bundler"

require_relative "strict_rename"

methods = { "visit" => %w[item], "carry" => %w[payload again] }.map do |name, args|
  Sigfactory::Parameters::Method.new(owner: "::Chain", name:, callers: ["::Chain"], open: nil,
    parameters: args.map { Sigfactory::Facts::Parameter.new(kind: "req", name: _1) })
end
def outcomes(text)
  scope = Module.new
  scope.module_eval(text)
  outsider = Object.new
  def outsider.stamp = :other
  [true, false].map { scope::Chain.new.start(_1, outsider) }
end

["Token.new", "other", "flag ? Token.new : other", "flag ? other : Token.new"].each do |entry|
  Dir.mktmpdir do |root|
    FileUtils.mkdir_p("#{root}/sig/own_results")
    File.write("#{root}/Steepfile", "target :app do\n disable_collection\n check 'chain.rb'\n signature 'sig'\nend\n")
    own = "#{root}/sig/own_results/results.rbs"
    File.write(own, <<~RBS)
      class ::Token
        def stamp: () -> untyped
      end
      class ::Chain
        def start: (untyped, untyped) -> untyped
        private def visit: (untyped item) -> untyped
        private def carry: (untyped payload, untyped again) -> untyped
      end
    RBS
    source = <<~SRC
      class Token
        def stamp = 1
      end
      class Chain
        def start(flag, other) = carry(#{entry}, true)
        private
        def visit(item) = carry(item, false)
        def carry(payload, again)
          visit(payload) if again
          payload.stamp
        end
      end
    SRC
    path = "#{root}/chain.rb"
    File.write(path, source)
    current = -> { Sigfactory::ScarpProject.new(root) }
    CombinedParameters.settle(root, methods, current.call, &current)
    before, = rename(root, false)
    seed = entry == "Token.new"
    calls = current.call.calls
    graph = NominalInputs.new(source, methods, calls).extract
    if seed
      missing = calls.reject { _1.name == "visit" }
      [missing, calls + [calls.find { _1.name == "visit" }]].each do |tampered|
        begin
          NominalInputs.new(source, methods, tampered).extract
          raise "accepted inconsistent observations"
        rescue NominalInputs::Unsupported
          next
        end
      end
    end
    claims = Inference::ResultGraph.new(graph).solve.select { |_, r| r.settled? }.transform_values(&:values)
    raise unless Inference::Minimality.valid?(graph, claims, Inference::Minimality.ranks(graph))
    tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("chain.rb", 1, source: source))
    supported = ForwardFrames.check(tree.children.last, claims, constructor: :Token, observer: :stamp)
    raise "frame support mismatch" unless supported == seed
    claims = {} unless supported
    rows = CombinedParameters.evaluate(current.call, methods, root)
    additions = rows.filter_map do |row|
      next if row.parameter == "again" || !claims.key?(row.method)
      row.with(type: claims.fetch(row.method).first, reason: nil)
    end
    prior = rows.select(&:type)
    CombinedParameters.write(root, methods, additions + prior, previous: prior) unless additions.empty?
    verified = CombinedParameters.decide(current.call, methods, root)
    raise unless verified.to_set == (additions + prior).to_set
    raise before.inspect unless before["verdict"] == "refused"
    raise unless current.call.diagnostics.empty?
    signature = File.read(own)
    original = outcomes(source)
    after, edits = rename(root, seed)
    text = File.read(path)
    raise unless outcomes(text) == original
    if seed
      raise after.inspect unless after.values_at("verdict", "proof", "assumptions", "blockers") == ["written", "proven", 0, 0]
      raise unless edits.map { _1.values_at("kind", "line") }.sort == [["call", 10], ["def", 2], ["signature", 2]]
      raise unless text == source.gsub("stamp", "mark") && File.read(own) == signature.sub("stamp", "mark")
      raise unless current.call.diagnostics.empty?
    else
      raise unless after["verdict"] == "refused" && text == source && File.read(own) == signature
    end
    puts [entry, before["verdict"], after["verdict"], original].inspect
  end
end
