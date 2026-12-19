# frozen_string_literal: true

# Compare a checker result with a separate view of the same source.
# Agreement is an observation, never permission to emit a signature.
require "sigfactory"
require "scarp"
require "tmpdir"

# A small origin calculus for this fixture. The signature gives known
# the type Left, and the fixture owns Left.new and Left#stamp. Never
# infer either premise from the proposed result.
class Origin
  def initialize
    @values = { known: true }
  end

  def direct?(body)
    statements = body.type == :begin ? body.children.dup : [body]
    call = statements.pop
    return false unless call.type == :send && call.children.drop(1) == [:stamp]
    statements.each do |write|
      return false unless write.type == :lvasgn
      name, rhs = write.children
      return false unless rhs.type == :lvar
      @values[name] = @values.fetch(rhs.children.first, false)
    end
    left?(call.children.first)
  end

  def left?(node)
    return false unless node
    case node.type
    when :begin then node.children.size == 1 && left?(node.children.first)
    when :lvar then @values.fetch(node.children.first, false)
    when :if
      cond, yes, no = node.children
      cond.type == :lvar && left?(yes) && left?(no)
    when :send
      owner, name, *args = node.children
      name == :new && args.empty? && owner&.type == :const && owner.children == [nil, :Left]
    else false
    end
  end
end

cases = {
  shadow_alias: "v = known; v = unknown; (flag ? Left.new : v).stamp",
  restore: "v = unknown; v = known; (flag ? Left.new : v).stamp",
  chain: "v = known; w = v; (flag ? w : known).stamp",
  mixed_append: "a = [Left.new]; a << unknown; (flag ? known : a.last).stamp",
  mixed_tap: "a = [Left.new].tap { |v| v << unknown }; (flag ? known : a.last).stamp",
  mixed_known: "a = [known]; a << unknown; (flag ? Left.new : a.last).stamp",
  append: "a = [Left.new]; a << unknown; a.last.stamp",
  replace: "a = [Left.new]; b = a; b[0] = unknown; a.first.stamp",
  tapped: "[Left.new].tap { |a| a << unknown }.last.stamp",
  keyed: "h = {v: Left.new}; h[:v] = unknown; h[:v].stamp",
  multiple: "a = [Left.new]; a[0], = [unknown]; a.first.stamp",
  mutation: "a = [Left.new]; a.replace([unknown]); a.first.stamp",
  typed: "(flag ? Left.new : known).stamp",
  external: "(flag ? Left.new : unknown).stamp",
  reassigned: "known = unknown; (flag ? Left.new : known).stamp",
  shadowed: "[unknown].map { |known| (flag ? Left.new : known).stamp }.first",
  conditional: "known = unknown if flag; (flag ? known : Left.new).stamp",
  captured: "[unknown].each { |z| known = z }; (flag ? Left.new : known).stamp",
  aliased: "other = known; (flag ? Left.new : other).stamp",
  array: "[known, unknown].last.stamp",
  destructured: "v, = [flag ? Left.new : unknown]; v.stamp",
  nested: "known = flag ? known : unknown; known.stamp",
  typed_send: "(flag ? Left.new : Left.new).stamp"
}
source = <<~SRC
  class Left
    def stamp = 1
  end
  class Right
    def stamp = :other
  end
  class Probe
    #{cases.map { |name, body| "def #{name}(flag, known, unknown); #{body}; end" }.join("\n  ")}
  end
SRC
signature = <<~RBS
  class Left
    def stamp: () -> Integer
  end
  class Right
    def stamp: () -> Symbol
  end
  class Probe
    #{cases.keys.map { |name| "def #{name}: (bool, Left, untyped) -> untyped" }.join("\n  ")}
  end
RBS
runtime = Module.new
runtime.module_eval(source)
instance = runtime::Probe.new
Dir.mktmpdir do |root|
  File.write("#{root}/Steepfile", "target :app do\n  check 'app.rb'\n  signature 'app.rbs'\nend\n")
  File.write("#{root}/app.rb", source)
  File.write("#{root}/app.rbs", signature)
  scarp = Sigfactory::ScarpProject.new(root)
  steep = Sigfactory::Project.new(root).read_as(scarp)
  guarded, checked = [scarp, steep].map { |project| project.results.to_h { [_1.name, _1.body] } }
  file = scarp.instance_variable_get(:@files).fetch("app.rb")
  raw = file.fetch("results").to_h { [_1.fetch("method_name"), _1.fetch("body_type")] }
  buffer = Parser::Source::Buffer.new("app.rb", 1, source: source)
  tree = Steep::Source.new_parser.parse(buffer)
  methods = tree.children.last.children.last.children.to_h { [_1.children.first, _1.children.last] }
  recovered = []
  rejected = []
  cases.each_key do |name|
    actual = [true, false].map { instance.public_send(name, _1, runtime::Left.new, runtime::Right.new).class }.uniq
    types = [raw, guarded, checked].map { _1.fetch(name.to_s) }
    if types == ["::Integer", "untyped", "::Integer"]
      rejected << name if actual.include?(Symbol)
      if Origin.new.direct?(methods.fetch(name))
        raise "unsafe recovery: #{name}" unless actual == [Integer]
        recovered << name
      end
    end
    puts [name, *types, actual.join("|")].join("\t")
  end
  raise recovered.inspect unless recovered.sort == %i[aliased chain restore typed]
  raise rejected.inspect unless rejected.sort == %i[mixed_append mixed_tap]
  puts "recovered=#{recovered.join(',')} unsafe_agreement=#{rejected.join(',')}"
end
