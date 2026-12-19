require "json"
require "rbs"
require "csv"
require "parser/ruby34"
def visit(nodes,parent,decls)
  nodes.each do |n|
    case n
    when RBS::AST::Declarations::Class,RBS::AST::Declarations::Module
      path=n.name.to_s
      owner=path.start_with?("::") ? path.delete_prefix("::") : (parent+[path]).join("::")
      visit(n.members,[owner],decls)
    when RBS::AST::Members::AttrReader,RBS::AST::Members::AttrAccessor
      next unless n.kind==:instance
      decls[[parent.last,n.name.to_s]]<<[n.location.buffer.name,n.location.start_line,["() -> #{n.type}"]]
    when RBS::AST::Members::MethodDefinition
      next unless n.instance?
      decls[[parent.last,n.name.to_s]]<<[n.location.buffer.name,n.location.start_line,n.overloads.map{|o|o.method_type.to_s}]
    end
  end
end
decls=Hash.new{|h,k|h[k]=[]}
%w[rbs parser csv].each do |g|
  Dir["#{Gem.loaded_specs.fetch(g).full_gem_path}/sig/**/*.rbs","#{Gem.loaded_specs.fetch("rbs").full_gem_path}/stdlib/#{g}/**/*.rbs"].sort.each do |file|
    buffer=RBS::Buffer.new(name:file,content:File.read(file))
    visit(RBS::Parser.parse_signature(buffer).last,[],decls)
  end
end
rows=JSON.parse(File.read(ARGV.fetch(0)))["snapshot"].select{|r|r["fragment"]}.map{|r|r["fact"]}.uniq
rows+=JSON.parse(File.read(ARGV.fetch(1))).map{|r|r["result"]}
raise unless rows.size==12
rows.each do |r|
  k=r.values_at("owner","name")
  r["shipped"]=decls[k]
  p [*k,r["shipped"].flat_map(&:last)]
end
File.write(ARGV.fetch(2),JSON.pretty_generate(rows))
