# Controls for the nil split. Only generated programs run in this file.
require_relative "observer"
require "fileutils"

def specimen(entry, operator = "&.")
  <<~SRC
    class Token
      def stamp = 1
    end
    class Chain
      def start(flag, other) = (#{entry})
      private
      def visit(item) = carry(item, false)
      def carry(payload, again)
        visit(payload) if again
        payload#{operator}stamp
      end
    end
  SRC
end

SAFE_CONTROLS = {
  known: ["carry(Token.new, true)", :conditional],
  nil_only: ["carry(nil, true)", :no_send],
  optional: ["if flag; carry(nil, true); else; carry(Token.new, true); end", :conditional],
  bypass: ["if flag; carry(nil, false); else; carry(Token.new, true); end", :conditional],
  false_payload: ["if flag; carry(false, false); else; carry(Token.new, true); end", :foreign],
  external: ["if flag; carry(other, false); else; carry(Token.new, true); end", :foreign],
  falsey: ["if other; carry(Token.new, true); else; carry(other, false); end", :foreign],
  ordinary: ["if flag; carry(nil, false); else; carry(Token.new, true); end", :foreign]
}
out, two = ARGV
FileUtils.mkdir_p(out)
%w[result_graph minimality].each { require File.expand_path(_1, two) }
SAFE_CONTROLS.each do |name, (entry, verdict)|
  source = specimen(entry, name == :ordinary ? "." : "&.")
  cert = Flow::Observer.new(source).analyze
  raise name.to_s unless cert[:receiver_check] == verdict
  scope = Module.new
  scope.module_eval(source)
  outsider = Object.new
  def outsider.stamp = :foreign
  observed = [nil, false, true].product([nil, false, outsider]).map do |flag, other|
    scope::Chain.new.start(flag, other)
  rescue NoMethodError => e
    raise unless e.name == :stamp
    :missing
  end.uniq
  raise unless (observed.include?(:foreign) || observed.include?(:missing)) == (verdict == :foreign)
  # Independent projection of active observer inputs, retaining nil in
  # carry and visit even though that frame never supplies a receiver.
  graph = {}
  cert[:active].each do |from, _, to, copy, _|
    eq = graph[to] ||= Inference::Equation.new([], [], [])
    if copy && cert[:frames][from].first != :start
      eq.dependencies << from
    else
      eq.values << cert[:frames][to].last.first
    end
  end
  claims = Inference::ResultGraph.new(graph).solve.transform_values(&:values)
  raise unless Inference::Minimality.valid?(graph, claims, Inference::Minimality.ranks(graph))
  grouped = Hash.new { |h,k| h[k] = Set.new }
  claims.each { |i, values| grouped[cert[:frames][i].first].merge(values) }
  raise unless grouped[Flow::Observer::SINK] == cert[:observer_inputs].to_set
  if name == :optional
    raise unless grouped[:visit] == grouped[:carry] && grouped[:visit] == Set["::Token", "::NilClass"]
  end
  File.write(File.join(out, "#{name}.json"), JSON.pretty_generate(cert.merge(source: source)))
  puts [name, verdict, cert[:observer_inputs], observed].inspect
end
