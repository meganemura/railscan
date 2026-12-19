require "rbs"
require_relative "reader_owner"
dir=ARGV.fetch(0)
path="app/models/search.rb"
root=File.expand_path("verification/targets/lobsters")
file=File.join(root,path)
sites={}
visit(Prism.parse_file(file).value,"",path,sites)
raw=File.binread("#{dir}/search_extended.rbs")
raise unless Digest::SHA256.hexdigest(raw)=="868b3e8cc604c4b10568cdee89b96cabd8169527bf5f2cc73575dfe06a6ecd44"
sha=JSON.load_file("#{dir}/lobsters.json").assoc(path).fetch(1)
rows=RBS::Parser.parse_signature(raw).last.select{|c|c.name.to_s=="::Search"}.flat_map do |c|
  c.members.map do |m|
    owner,name=c.name.to_s,m.name.to_s
    private_method=m.visibility==:private
    raise name unless m.kind==:instance && m.overloads.size==1 && m.visibility==(name=="initialize" ? :private : nil)
    mt=m.overloads.first.method_type
    f=mt.type
    raise name unless !mt.block && !f.rest_positionals && !f.rest_keywords &&
      [f.optional_positionals,f.trailing_positionals,f.required_keywords,f.optional_keywords].all?(&:empty?)
    ref=Search.instance_method(name)
    raise name unless ref.owner.equal?(Search) && ref.parameters.all?{|kind,_|kind==:req}
    expected={owner:,name:,path:,sha:,line:sites.fetch([owner,name]).last,arity:f.required_positionals.size}
    source,line=ref.source_location
    raise name unless private_method ? Search.private_method_defined?(name) : Search.public_method_defined?(name)
    actual={owner:"::#{ref.owner.name}",name:ref.original_name.to_s,path:source.delete_prefix("#{root}/"),
            sha:Digest::SHA256.file(source).hexdigest,line:,arity:ref.arity}
    {member:{owner:,name:,signatures:[mt.to_s]},site:{expected:,actual:},hidden:private_method}
  end
end
File.write("#{dir}/search_sites.json",JSON.generate(rows))
