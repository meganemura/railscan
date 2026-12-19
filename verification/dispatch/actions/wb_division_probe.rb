require "rbs"
require "json"
loader=RBS::EnvironmentLoader.new
loader.add(library:"bigdecimal")
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
types=builder.build_instance(RBS::TypeName.parse("::Float")).methods.fetch(:/).method_types
# Only exact Integer under ordinary core inheritance. Unknown operands keep every arm.
raise unless types.all? { |m| m.type.required_positionals.size==1 && m.type.required_positionals.first.type.is_a?(RBS::Types::ClassInstance) }
exact=types.select { |m| Integer.ancestors.map(&:name).include?(m.type.required_positionals.first.type.name.to_s.delete_prefix("::")) }
raise unless exact.map { _1.type.return_type.to_s }==["::Float"]
src=File.read(ARGV.fetch(0)+"/leaf.rbs")
counts=src.lines.grep(/^  def count:/)
raise unless counts.size==2 && counts.all? { _1.chomp.end_with?(" -> untyped") }
puts JSON.generate({rbs:RBS::VERSION,integer:exact.map(&:to_s),unknown:types.map(&:to_s),
  hold:"untyped count; checker arm selection is insufficient",verified:false})
