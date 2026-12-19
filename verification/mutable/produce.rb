# frozen_string_literal: true

# Adapter for the unmodified 1522 receiver guard, in isolation. Only
# simple unqualified constructor sends have supplied nominal evidence.
require "digest"
require "json"
require "sigfactory"
require "scarp"
require "sigfactory/scarp_project"
require "tmpdir"
require_relative "inputs"

peer = File.expand_path(ARGV.fetch(0))
raise "unrecognized ReceiverPaths" unless Digest::SHA256.file(peer).hexdigest == "cc6c8b8f0e164f33d75121638e886a4fb1d71e68c20b0a0cd6c68763966b04cf"
require peer

def guard(source, call)
  root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("control.rb", 1, source: source))
  parents = {}.compare_by_identity
  visit = lambda do |node|
    node.children.grep(Parser::AST::Node).each do |child|
      parents[child] = node
      visit.call(child)
    end
  end
  visit.call(root)
  known = ->(node) { node.type == :send && node.children[1] == :new }
  checker = Sigfactory::ReceiverPaths.new(parents, known)
  send = root.children.last.children.last.children.last
  raise "wrong observation" unless send.children[1] == :consume
  checker.guard(call, send).arguments.first.last
end

rows = []
Inputs.each do |group, i, expected, code|
  rows << [group, i, expected, "def run(other); #{code}; end"]
end
src = +"class Token; end\nclass Ticket; end\nclass Foreign; end\nclass Relay\n  def consume(x) = x\n"
rbs = +"class Token\nend\nclass Ticket\nend\nclass Foreign\nend\nclass Relay\n  def consume: (untyped) -> untyped\n"
rows.each_with_index do |(_, _, _, source), i|
  src << "  #{source.sub('def run(', "def run#{i}(")}\n"
  rbs << "  def run#{i}: (untyped) -> untyped\n"
end
Dir.mktmpdir do |dir|
  File.write("#{dir}/Steepfile", "target :app do\n disable_collection\n signature 'source.rbs'\n check 'sample.rb'\nend\n")
  File.write("#{dir}/sample.rb", src << "end\n")
  File.write("#{dir}/source.rbs", rbs << "end\n")
  reports = [Sigfactory::Project, Sigfactory::ScarpProject].map do |backend|
    calls = backend.new(dir).calls(["sample.rb"]).select { _1.name == "consume" }.sort_by(&:line)
    raise "missing calls" unless calls.size == rows.size
    rows.zip(calls).each_with_index.map do |((group, i, expected, source), call), line|
      raise "order" unless call.line == line + 6
      initial = call.arguments.first.last
      final = guard(source, call)
      [group, i, Digest::SHA256.hexdigest(source), expected, initial, final]
    end
  end
  reports.each { |rs| warn rs.group_by(&:first).transform_values { _1.map { |r| r.last(2) }.tally }.inspect }
  raise "backend disagreement" unless reports.first == reports.last
  puts JSON.pretty_generate(reports.first)
end
