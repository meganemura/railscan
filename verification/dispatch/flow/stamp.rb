# Exercise a direct entry bypassing visit and the return to a caller
# after mutually recursive forwarding. All inputs here are synthetic.
require_relative "observer"
require "fileutils"

def source(entry, step)
  <<~SRC
    class Token
      def stamp = 1
    end
    class Chain
      def start(flag, other) = (#{entry})
      private
      def visit(item) = carry(item, #{step})
      def carry(payload, again)
        visit(payload) if again
        payload.stamp
      end
    end
  SRC
end

cases = {
  normal: ["carry(Token.new, true)", false, :conditional],
  external: ["carry(other, true)", false, :foreign],
  bypass: ["if flag; carry(other, false); else; carry(Token.new, true); end", false, :foreign],
  loop: ["carry(Token.new, true); carry(other, false)", true, :no_send],
  returns: ["carry(Token.new, flag); carry(other, false)", true, :foreign]
}
dir = ARGV.fetch(0)
FileUtils.mkdir_p(dir)
cases.each do |name, (entry, step, expected)|
  text = source(entry, step)
  cert = Flow::Observer.new(text).analyze
  raise name.to_s unless cert[:receiver_check] == expected
  if name == :bypass
    visit = cert[:live].map { cert[:frames].fetch(_1) }.select { _1.first == :visit }
    raise unless visit == [[:visit, ["::Token"]]] && cert[:observer_inputs].size == 3
  end
  File.write(File.join(dir, "#{name}.json"), JSON.pretty_generate(cert.merge(source: text)))
  puts [name, expected, cert[:observer_inputs], cert[:absent_sites]].inspect
end

# Emit positive or negative membership queries for every grounded visit
# and observer node. The facts remain relative to the supplied Horn graph.
lines = ["import Reach", "open Flow", "set_option maxRecDepth 4096"]
cases.each_key do |name|
  data = JSON.parse(File.read(File.join(dir, "#{name}.json")))
  rules = data.fetch("rules").map { |h, needs| "(#{h}, #{needs.inspect})" }
  ranks = data.fetch("ranks").map { |h, rank| "(#{h}, #{rank})" }
  lines << "private def rules_#{name} : List Rule := [#{rules.join(',')}]"
  lines << "private def proof_#{name} : Proof := [#{ranks.join(',')}]"
  lines << "theorem valid_#{name} : check rules_#{name} proof_#{name} = true := by decide +kernel"
  data.fetch("frames").each_with_index do |(method, _), i|
    next unless %w[visit __receiver__].include?(method)
    negative = data.fetch("live").include?(i) ? "" : "¬ "
    lines << "example : #{negative}Derive rules_#{name} #{2*i} := by"
    lines << "  rw [← Flow.exact _ _ valid_#{name}]; decide +kernel"
  end
end
File.write(File.join(dir, "Stamp.lean"), lines.join("\n") + "\n")
