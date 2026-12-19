require "parser/current"
require "sigfactory"
require "tempfile"
require_relative "overload_trace"
Decl = Data.define(:method_def,:method_name)
Defn = Data.define(:member)
CallInfo = Data.define(:method_decls)
class ProbeTyping
  def initialize(member)
    @member = member
  end
  def type_of(node:) = "untyped"
  def call_of(node:)
    CallInfo.new(node.children[1] == :inner ? [Decl.new(Defn.new(@member),:inner)] : [])
  end
end
project = Sigfactory::Project.allocate
node = Parser::CurrentRuby.parse("outer(inner(x))")
cases = ["(String) -> String | ...","(String) -> String | (Integer) -> Integer","(String) -> String | (Integer) -> String"]
tests = cases.map do |signature|
  m = RBS::Parser.parse_signature("class X\n def inner: #{signature}\nend").last.first.members.first
  ProbeTyping.new(m)
end
run = -> { tests.map { |t| project.send(:overload_by_untyped?,node,t) } }
baseline = run.call
Tempfile.create do |io|
  ENV["OVERLOAD_TRACE"] = io.path
  OverloadTrace.install
  raise unless baseline == [true,true,false] && baseline == run.call
  rows = File.readlines(io.path).map { JSON.parse(_1) }
  raise unless rows.map { _1["reason"] } == %w[unread disagreement uniform]
  raise unless rows.all? { _1["path"].size == 2 } && OverloadTrace.frames.empty?
  puts "unchanged decisions #{baseline}, nested paths #{rows.size}"
end
