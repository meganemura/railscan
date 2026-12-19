require "steep"
require "digest"
require "json"
require_relative "path"

def reviewed(file, prefix)
  s = File.binread(file)
  raise unless Digest::SHA1.hexdigest("blob #{s.bytesize}\0#{s}").start_with?(prefix)
  s
end

def guard(file, sha)
  m = Module.new
  m.module_eval(reviewed("tmp/prior/#{file}.rb",sha))
  m::Sigfactory::ReceiverPaths
end

OLD = guard("old","ecbc32a5")
NEW = guard("receiver_paths","a36ce4af")
fixtures = reviewed("tmp/effects2/prior_shop.rb","2eb33fde944aa0b66bbab94baac708383b4ca4f3")
CASES = eval(fixtures[/^entries = .*?^cases = entries.values/m])
raise unless CASES.size == 576

def guards(src)
  root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("prior.rb",1,source: src))
  parents = {}.compare_by_identity
  todo = [root]
  sink = nil
  todo.each do |node|
    sink = node.children.last if node.type == :send && node.children[1] == :consume
    node.children.grep(Parser::AST::Node).each { |child| parents[child] = node; todo << child }
  end
  raise unless sink
  [OLD,NEW].map { |k| !k.new(parents, ->(n){ n.type == :send && n.children[1] == :new }).lost?(sink) }
end

def base(code)
  src = "def run(other); #{code}; end"
  node = Prism.parse(src).value.statements.body.first
  path = EffectPath.new({run: node}).run(:run,:external)
  events = path[:events]
  status = if path[:gap]
    raise unless path[:gap] == "budget"
    :limit
  elsif events.any? { _1.first == :observe && _1.last == :external }
    :foreign
  else
    :safe
  end
  [status,*guards(src),events]
end
BASE = CASES.map { base(_1) }
warn BASE.map { _1.take(3) }.tally.inspect
raise unless BASE.map { _1.take(3) }.tally == {
  [:foreign,false,false]=>102, [:foreign,true,false]=>26,
  [:safe,false,true]=>294, [:safe,true,true]=>130,
  [:limit,false,false]=>18, [:limit,true,false]=>6
}
