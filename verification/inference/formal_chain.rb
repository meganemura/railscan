# frozen_string_literal: true

require_relative "formal_batch"
require "scarp"

# A closed generated family. The only declared entry is public and
# untyped. Inference candidates are private; all their callers are here.
length = Integer(ARGV.fetch(0, 8))
raise unless length >= 3
names = Array.new(length) { |i| "step_#{i}" }
methods = names.map do |name|
  Sigfactory::Parameters::Method.new(owner: "::Chain", name:, callers: ["::Chain"], open: nil,
    parameters: [Sigfactory::Facts::Parameter.new(kind: "req", name: "value")])
end

Dir.mktmpdir do |root|
  FileUtils.mkdir_p("#{root}/sig/own_results")
  File.write("#{root}/Steepfile", "target :app do\n disable_collection\n check 'chain.rb'\n signature 'sig'\nend\n")
  own = "#{root}/sig/own_results/results.rbs"
  initial = "class ::Chain\n  def start: (untyped) -> untyped\n" +
    names.map { "  private def #{_1}: (untyped value) -> untyped\n" }.join + "end\n"
  body = names.each_with_index.map do |name, i|
    expr = i == length - 1 ? "value" : "#{names[i+1]}((value ? value : 0).abs)"
    "  def #{name}(value) = #{expr}"
  end.join("\n")
  mid = length / 2
  { known: "", extra: "step_#{mid}(outside)", mixed: "step_#{mid}(outside ? 1 : outside)" }.each do |mode, entry|
    File.write("#{root}/chain.rb", <<~SRC)
      class Chain
        def start(outside)
          #{entry}
          step_0(1)
        end
        private
      #{body}
      end
    SRC
    snapshot = SourceSnapshot.new(root, ["Steepfile"])
    ENV.fetch("STRATEGIES", "plain,replay,batch").split(",").map(&:to_sym).each do |strategy|
      raise unless %i[plain replay batch].include?(strategy)
      File.write(own, initial)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      current = Sigfactory::ScarpProject.new(root)
      if strategy == :batch
        result = FormalBatch.run(root, methods, snapshot, current)
      else
        result = CombinedParameters.settle(root, methods, current) do
          slots = []
          if strategy == :replay
            # Re-evaluate on the preceding checked project, never a new
            # checker loading its own freshly proposed parameter header.
            decisions = CombinedParameters.decide(current, methods, root)
            slots = decisions.select { _1.type == "::Integer" }.map { [_1.owner, _1.method, _1.parameter] }
          end
          current = FormalProject.new(root, slots, snapshot, consumers: names.map(&:to_sym))
        end
      end
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      types = File.read(own).scan(/private def \w+: \((\S+) value/).flatten
      puts [mode, strategy, result[:status], types.count("::Integer"), length, elapsed.round(3)].inspect
      expected = strategy == :plain ? 1 : mode == :known ? length : mid
      raise types.inspect unless result[:status] == "confirmed" && types == ["::Integer"] * expected + ["untyped"] * (length - expected)
    end
  end
end
