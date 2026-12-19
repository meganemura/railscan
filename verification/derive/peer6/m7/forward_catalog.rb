require "stringio"
require "rbs"
def catalog(root)
  result={}
  Dir.glob("#{root}/sig/**/*.rbs").sort.each do |path|
    RBS::Parser.parse_signature(File.read(path)).last.each do |decl|
      next unless decl.respond_to?(:members) && !RBS::AST::Declarations::Interface.eql?(decl.class)
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        key=decl.name.to_s+(m.kind==:singleton ? "." : "#")+m.name.to_s
        links=m.annotations.map(&:string).grep(/^forwards_to: /)
        raise key if result.key?(key) || links.size>1
        result[key]=[path,m,links.first&.delete_prefix("forwards_to: ")]
      end
    end
  end
  result
end
require_relative "mint_replay"
require "fileutils"
require "open3"
def builder(root)
  l=RBS::EnvironmentLoader.new
  l.add(path:Pathname("#{root}/sig"))
  env=RBS::Environment.from_loader(l).resolve_type_names
  [RBS::DefinitionBuilder.new(env:env),env.class_decls.keys.to_h{|k|[k.to_s,k]}]
end
def branches(m)
  m.overloads.map{|o|o.method_type.to_s}
end
def bound(m,owner)
  m && m.defined_in.to_s==owner && m.accessibility==:public
end
def slots(m)
  branches=m.overloads.map do |o|
    t=o.method_type.type
    a={"return"=>t.return_type}
    [*t.required_positionals,*t.optional_positionals,*t.trailing_positionals].each_with_index{|p,i|a["pos#{i}"]=p.type}
    a["*"]=t.rest_positionals.type if t.rest_positionals
    a["**"]=t.rest_keywords.type if t.rest_keywords
    t.required_keywords.merge(t.optional_keywords).each{|k,p|a["kw:#{k}"]=p.type}
    a
  end
  branches.flat_map(&:keys).uniq.to_h do |k|
    ts=branches.map{|b|b[k]&.to_s}
    [k,ts.all?{|t|t && !t.include?("untyped") && !%w[bot void].include?(t)}]
  end
end
