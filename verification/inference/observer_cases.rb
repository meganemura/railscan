# frozen_string_literal: true

require_relative "formal_project"
require_relative "nominal_inputs"
require_relative "forward_frames"
require_relative "strict_rename"

# Closed counterfactuals only. Reuse the Writer's exact method shapes;
# no fixture source or signature is published or modified in place.
def sample(entry, step, observation)
  <<~SRC
    class ParcelTicket
      def stamp = #{observation}
    end
    class ParcelRelay
      def start(flag, other); #{entry}; end
      private
      def visit(item) = carry(item, #{step})
      def carry(payload, again)
        visit(payload) if again
        payload.stamp
      end
    end
  SRC
end

def outcomes(source)
  scope = Module.new
  scope.module_eval(source)
  other = Object.new
  def other.stamp = :foreign
  [true, false].map do |flag|
    scope::ParcelRelay.new.start(flag, other)
  rescue SystemStackError
    :diverged
  end
end

base = File.expand_path(ARGV.fetch(0))
methods = CombinedParameters.read(base).last.select { _1.owner == "::ParcelRelay" }
raise unless methods.size == 2
seed = "carry(ParcelTicket.new, true)"
examples = {
  normal: [seed, false, "1"],
  external: ["carry(other, true)", false, "1"],
  bypass: ["if flag; carry(other, false); else; #{seed}; end", false, "1"],
  loop: ["#{seed}; carry(other, false)", true, "1"],
  returns: ["carry(ParcelTicket.new, flag); carry(other, false)", true, "1"],
  callee: [seed, false, "__callee__"],
  method: [seed, false, "__method__"]
}
examples.each do |label, args|
  Dir.mktmpdir do |root|
    source = sample(*args)
    path = "#{root}/chain.rb"
    File.write(path, source)
    File.write("#{root}/Steepfile", "target :app do\n disable_collection\n check 'chain.rb'\n signature 'sig'\nend\n")
    FileUtils.mkdir_p("#{root}/sig")
    %w[parcel_ticket parcel_relay].each do |name|
      FileUtils.cp("#{base}/sig/sigfactory/#{name}.rbs", "#{root}/sig/")
    end
    calls = Sigfactory::ScarpProject.new(root).calls
    begin
      graph = NominalInputs.new(source, methods, calls).extract
      claims = Inference::ResultGraph.new(graph).solve.select { |_, a| a.settled? }.transform_values(&:values)
      tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("chain.rb", 1, source: source))
      ready = claims.size == 2 && ForwardFrames.check(tree.children.last, claims, constructor: :ParcelTicket, observer: :stamp)
    rescue NominalInputs::Unsupported
      ready = false
    end
    raise label.to_s unless ready == (label == :normal)
    before = outcomes(source)
    if %i[normal callee method].include?(label)
      # Deliberately bypass the observer check for the negative control.
      # Use a disposable copy with the already checked recursive inputs.
      settled = File.expand_path(ARGV.fetch(1))
      FileUtils.cp("#{settled}/sig/sigfactory/parcel_relay.rbs", "#{root}/sig/")
      FileUtils.cp("#{settled}/sig/own_results/results.rbs", "#{root}/sig/")
      result, = rename(root, true, "ParcelTicket#stamp")
      after = outcomes(File.read(path))
      puts [label, ready, result["verdict"], result["proof"], before, after].inspect
      if ready
        raise unless result["proof"] == "proven" && after == before && after == [1, 1]
      else
        raise unless result["verdict"] == "refused" && File.read(path) == source
        hypothetical = outcomes(source.gsub("stamp", "mark"))
        raise unless before == [:stamp, :stamp] && hypothetical == [:mark, :mark]
      end
    else
      puts [label, ready, before].inspect
    end
  end
end
