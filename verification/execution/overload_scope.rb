require_relative "../../lib/sigfactory/project"
require "parser/ruby34"

# This is a gate sensitivity test. Only the nominated argument is
# untyped, and only its parent call has declarations. It does not
# reconstruct a project typing from a body or from exported signatures.
def walk(node, &block)
  return unless Parser::AST::Node === node
  yield node
  node.children.each { |x| walk(x, &block) }
end

file, line = ARGV
root = Parser::Ruby34.parse(File.read(file))
targets = []
walk(root) do |d|
  next unless d.type == :def
  body = d.children.last
  walk(body) do |x|
    next unless x.type == :send && x.children[1] == :+ && x.loc.selector.line == Integer(line)
    targets << [body,x]
  end
end
raise unless targets.size == 2
loader = RBS::EnvironmentLoader.new
loader.add(library: "bigdecimal")
env = RBS::Environment.from_loader(loader).resolve_type_names
method = RBS::DefinitionBuilder.new(env: env).build_instance(RBS::TypeName.parse("::Integer")).methods.fetch(:+)
arm = Data.define(:method_type)
member = Data.define(:overloads)
definition = Data.define(:member)
decl = Data.define(:method_def)
call = Data.define(:method_decls)
arms = method.method_types.map { |t| arm.new(t) }
project = Sigfactory::Project.allocate
targets.each do |body,node|
  arg = node.children.fetch(2)
  raise unless body.type == :begin
  tail = body.children.last
  [[false,arms,false],[true,arms.take(1),false],[true,arms,true]].each do |dynamic,choices,expected|
    typing = Object.new
    typing.define_singleton_method(:type_of) { |node:| dynamic && node.equal?(arg) ? "untyped" : "::Integer" }
    selected = node
    typing.define_singleton_method(:call_of) do |node:|
      call.new(node.equal?(selected) ? [decl.new(definition.new(member.new(choices)))] : [])
    end
    result = [body,node,tail].map { |x| project.send(:overload_by_untyped?,x,typing) }
    raise result.inspect unless result == [expected,expected,false]
    full, last = [body,tail].map { |x| project.send(:body_type,x,typing,{}) }
    raise [full,last].inspect unless full == (expected ? "untyped" : "::Integer") && last == "::Integer"
    p [node.loc.selector.column, dynamic, choices.size, result]
  end
end
