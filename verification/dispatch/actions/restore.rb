# Rebuild a definition ledger directly from an unmodified artifact and checkout.
require "prism"
require "json"
require "digest"
require "rbs"
root,saved,prefix = ARGV
facts = JSON.parse(File.read("#{saved}/full/facts.json"))
folder = "#{saved}/full/sig/sigfactory"
index = Hash.new { |h,k| h[k] = [] }
Dir.glob("**/*.rbs",base:folder).each do |file|
  RBS::Parser.parse_signature(File.read("#{folder}/#{file}")).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless m.overloads.one?
      index[[decl.name.to_s,m.name.to_s,m.kind]] << [file,m.overloads.first.method_type.type.return_type.to_s]
    end
  end
end
rows = []
Dir.glob("app/controllers/**/*.rb",base:root).sort.each do |path|
  src = File.binread("#{root}/#{path}")
  sha = Digest::SHA256.hexdigest(src)
  raise path unless facts.dig("inputs","files",path) == sha
  ast = Prism.parse(src)
  raise path unless ast.success?
  walk = lambda do |node,owner|
    case node
    when Prism::ClassNode,Prism::ModuleNode
      name = node.constant_path.slice
      owner = name.start_with?("::") ? name : "#{owner}::#{name}"
    when Prism::DefNode
      name = node.name.to_s
      key = [owner,name,node.receiver ? :singleton : :instance]
      raise key.inspect unless index[key].one?
      file,old = index[key].first
      loc = {"path"=>path,"line"=>node.location.start_line}
      hosts = facts["controllers"].filter_map { |c| c["name"] if c.dig("defined",name) == loc }
      match = hosts.include?(owner)
      rows << {path:,sha:,owner:,name:,file:,old:,hosts:,match:,byte:node.name_loc.start_offset,
        status:old == "untyped" ? "unknown" : "existing"}
    end
    node.compact_child_nodes.each { walk.call(_1,owner) }
  end
  walk.call(ast.value,nil)
end
p rows.size
File.write(prefix+".json",JSON.pretty_generate(rows))
