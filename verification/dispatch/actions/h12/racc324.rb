require "test_helper"
require "prism"
require "digest"
require "json"
out=ARGV.shift
grammar=ENV.fetch("GRAMMAR","ruby34")
raise unless grammar.match?(/\Aruby\d\d\z/)
file=Gem.loaded_specs.fetch("parser").full_gem_path+"/lib/parser/#{grammar}.rb"
tree=Prism.parse_file(file)
raise unless tree.success?
defs=[]
tree.value.breadth_first_search do |d|
  defs<<d if Prism::DefNode===d && d.name.to_s.match?(/\A_reduce_\d+\z/)
  false
end
raise if defs.empty?
Dir.mktmpdir do |root|
  Probe.write(root,"hidden.gemspec",'Gem::Specification.new { |s| s.name = "hidden" }')
  Probe.write(root,"lib/hidden.rb","class Hidden\n"+defs.map(&:slice).join("\n")+"\nend\n")
  status,_,err=Shop.sigfactory(root,"init")
  raise err unless status==0
  File.write("#{root}/config/sigfactory.rb","Sigfactory.types_from_bodies = true\n")
  status,_,err=Shop.sigfactory(root,"rbs")
  raise err unless status==0
  text=File.read("#{root}/sig/sigfactory/hidden.rbs")
  methods=RBS::Parser.parse_signature(text).last.first.members.grep(RBS::AST::Members::MethodDefinition)
  rows=methods.to_h{|m|[m.name,m.overloads.first.method_type.type.return_type.to_s]}
  raise unless rows.size==defs.size
  File.write(out,JSON.generate({sha:Digest::SHA256.file(file).hexdigest,rows:}))
  p rows.values.tally
end
