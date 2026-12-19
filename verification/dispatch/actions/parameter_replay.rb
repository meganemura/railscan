require "rbs"
require "fileutils"
require "json"
require "digest"
base, candidate, output, *selection = ARGV
raise if File.exist?(output)
def parameters(src)
  table = {}
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless m.overloads.one?
      t = m.overloads.first.method_type.type
      next unless t.is_a?(RBS::Types::Function)
      if ENV["INCLUDE_RETURNS"] == "1"
        result_key = [decl.name.to_s,m.kind,m.name,:return]
        raise if table.key?(result_key)
        table[result_key] = t.return_type
      end
      %i[required_positionals optional_positionals required_keywords optional_keywords].each do |role|
        items = t.public_send(role)
        items = items.each_with_index.map { |v,i| [i,v] } if items.is_a?(Array)
        items.each do |i,v|
          key = [decl.name.to_s,m.kind,m.name,role,i,v.name]
          raise key.inspect if table.key?(key)
          table[key] = v.type
        end
      end
    end
  end
  table
end
edits = []
patched = {}
Dir.glob("**/*.rbs",base:base).sort.each do |file|
  src = File.read("#{base}/#{file}")
  dest = File.read("#{candidate}/#{file}")
  next if src == dest
  targets = parameters(dest)
  replacements = []
  parameters(src).each do |key,t|
    next unless t.to_s == "untyped"
    u = targets.fetch(key)
    next if u.to_s.include?("untyped")
    id = edits.size.to_s
    active = selection.include?(id)
    edits << {id:,key:,file:,type:u.to_s,active:,source:Digest::SHA256.hexdigest(src),candidate:Digest::SHA256.hexdigest(dest)}
    replacements << [t.location.start_pos,u.location.source] if active
  end
  replacements.sort.reverse_each do |offset,type|
    raise unless src[offset,7] == "untyped"
    src[offset,7] = type
  end
  RBS::Parser.parse_signature(src)
  patched[file] = src
end
raise unless selection.sort == edits.select { _1[:active] }.map { _1[:id] }.sort
FileUtils.cp_r(base,output)
patched.each { |file,src| File.write("#{output}/#{file}",src) }
File.write(output+".json",JSON.pretty_generate({verified:false,edits:}))
edits.each { p _1.values_at(:id,:key,:active) }
