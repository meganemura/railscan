# frozen_string_literal: true

# Recreate 1526 stamp.rb and safe_cases.rb inputs using the same sealed
# source template. Do not evaluate a file supplied by an application.
require "digest"

folder = File.expand_path(ARGV.fetch(0))
{ "flow.rb" => "72edfb61c8d51aa0310b6e057da540c8c8999b630aefa3757755a0d5db2a5d69",
  "observer.rb" => "5cb2a92022f5c534538904f6317d48b5f42f79430cd1249e79e3f7935cc02961" }.each do |file, sha|
  raise "unexpected reader" unless Digest::SHA256.file(File.join(folder, file)).hexdigest == sha
end
require File.join(folder, "observer")

def specimen(entry, step, operator)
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
        payload#{operator}stamp
      end
    end
  SRC
end

def pairs(xs)
  "[" + xs.map { |i, v| "(#{i}, #{v.inspect})" }.join(", ") + "]"
end

def trial(name, entry, step, op, expected)
  src = specimen(entry, step, op)
  data = Flow::Observer.new(src).analyze
  raise "peer mismatch" unless data.fetch(:receiver_check) == expected
  frames = data.fetch(:frames)
  roots = frames.each_index.select { frames[_1].first == :start }
  program = frames.each_index.map { [_1, []] }
  edges = (data.fetch(:active) + data.fetch(:blocked)).sort_by(&:last)
  raise "duplicate occurrence" unless edges.map(&:last).uniq.size == edges.size
  edges.each { |i, _, j, _, _| program.fetch(i).last << j }
  sites = []
  checks = []
  frames.each_with_index do |(method, args), i|
    next unless method == :carry
    value, again = args
    # Independently reconstruct the whole carry schedule from the
    # template and frame tuple, never the observer's live frame list.
    prior = case again
            when "::TrueClass", "truthy" then [frames.index([:visit, [value]]) || raise("missing visit")]
            when "::FalseClass", "::NilClass", "falsey" then []
            else raise "unknown branch"
            end
    nav = op == "&."
    children = prior.dup
    unless nav && value == "::NilClass"
      children << (frames.index([:__receiver__, [value]]) || raise("missing sink"))
    end
    raise "schedule mismatch" unless program[i].last == children
    tag = { "::Token" => "token", "::NilClass" => "nilValue", "::FalseClass" => "falseValue" }.fetch(value, "external")
    site = "⟨#{i}, #{prior.inspect}, .#{tag}, #{nav}⟩"
    sites << site
    called = data.fetch(:active).any? { |from, _, to, *| from == i && frames[to].first == :__receiver__ }
    checks << "example : active p_#{name} #{site} = #{called} := by decide +kernel"
  end
  verdict = { conditional: "tokenOnly", foreign: "foreign", no_send: "noSend" }.fetch(expected)
  puts "def g_#{name} : Program := #{pairs(program)}",
       "def p_#{name} : Flow.Proof := #{pairs(data.fetch(:ranks))}",
       "def s_#{name} : List Occurrence := [#{sites.join(', ')}]",
       "example : compile #{roots.inspect} g_#{name} = #{pairs(data.fetch(:rules))} := by decide +kernel",
       "theorem valid_#{name} : Flow.check (compile #{roots.inspect} g_#{name}) p_#{name} = true := by decide +kernel",
       "example : classify p_#{name} s_#{name} = .#{verdict} := by decide +kernel",
       "example : accept #{roots.inspect} g_#{name} p_#{name} s_#{name} s_#{name}.tail = false := by decide +kernel",
       *checks
  if expected == :conditional
    puts "theorem eligible_#{name} : Eligible #{roots.inspect} g_#{name} s_#{name} := " \
         "(exactVerdict valid_#{name} _).mp (by decide +kernel)"
  else
    puts "theorem refuse_#{name} : ¬ Eligible #{roots.inspect} g_#{name} s_#{name} := " \
         "fun h => (by decide +kernel : classify p_#{name} s_#{name} ≠ .tokenOnly) ((exactVerdict valid_#{name} _).mpr h)"
  end
  warn "#{name} #{verdict} #{sites.size} #{Digest::SHA256.hexdigest(src)}"
end

puts "import Observer", "open Observer Sequence", "set_option maxRecDepth 4096"
token = "carry(Token.new, true)"
mix = "if flag; carry(other, false); else; #{token}; end"
trial(:normal, token, false, ".", :conditional)
trial(:external, "carry(other, true)", false, ".", :foreign)
trial(:bypass, mix, false, ".", :foreign)
trial(:loop, "#{token}; carry(other, false)", true, ".", :no_send)
trial(:returns, "carry(Token.new, flag); carry(other, false)", true, ".", :foreign)
trial(:known, token, false, "&.", :conditional)
trial(:nil_only, "carry(nil, true)", false, "&.", :no_send)
trial(:optional, "if flag; carry(nil, true); else; #{token}; end", false, "&.", :conditional)
nullable = "if flag; carry(nil, false); else; #{token}; end"
trial(:safe_bypass, nullable, false, "&.", :conditional)
trial(:false_payload, "if flag; carry(false, false); else; #{token}; end", false, "&.", :foreign)
trial(:safe_external, mix, false, "&.", :foreign)
trial(:falsey, "if other; #{token}; else; carry(other, false); end", false, "&.", :foreign)
trial(:ordinary, nullable, false, ".", :foreign)
