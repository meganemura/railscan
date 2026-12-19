# frozen_string_literal: true
require "json"
require "rbs"
require "digest"

# A disagreement blocks promotion. Agreement alone does not establish dispatch.
module SeedContracts
  module_function

  def collect(node,out)
    case node
    when Array then node.each { collect(_1,out) }
    when Hash
      if node.key?("seeds")
        out.concat(node.fetch("seeds"))
      elsif node.key?("seed")
        out << node.fetch("seed")
      end
      node.each_value { collect(_1,out) }
    end
  end

  def declarations(decls,targets,index,path,parent="")
    decls.each do |decl|
      next unless RBS::AST::Declarations::Class === decl || RBS::AST::Declarations::Module === decl
      owner = decl.name.absolute? ? decl.name.to_s : "#{parent}::#{decl.name}"
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        kinds = m.kind == :singleton_instance ? [".","#"] : [m.kind == :singleton ? "." : "#"]
        kinds.each do |sep|
          key = owner+sep+m.name.to_s
          next unless targets.include?(key)
          index.fetch(key) << {file:path,sha:Digest::SHA256.file(path).hexdigest,
            line:m.location.start_line,extension:m.overloading?,
            returns:m.overloads.map { _1.method_type.type.return_type.to_s }}
        end
      end
      declarations(decl.members,targets,index,path,owner)
    end
  end

  def status(entries)
    values = entries.flat_map { _1[:returns] }.uniq
    return "unresolved" unless entries.any? { !_1[:extension] } && values.any?
    return "hold" unless values.one? && !values.first.match?(/\buntyped\b/)
    "single_return_in_inputs"
  end
end

if $PROGRAM_NAME == __FILE__
  file,out,*roots = ARGV
  evidence = JSON.parse(File.read(file))
  hits = []
  SeedContracts.collect(evidence.fetch("evidence"),hits)
  targets = hits.flat_map { _1.fetch("call").fetch("method_decls") }.uniq
  index = targets.to_h { [_1,[]] }
  roots.flat_map { Dir[File.join(_1,"**/*.rbs")] }.uniq.sort.each do |path|
    SeedContracts.declarations(RBS::Parser.parse_signature(File.read(path)).last,targets,index,path)
  end
  states = index.transform_values { SeedContracts.status(_1) }
  p states
  File.write(out,JSON.pretty_generate({boot:evidence["boot"],roots:,states:,index:,hits:hits.uniq}))
end
