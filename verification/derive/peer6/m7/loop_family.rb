require "rbs"
require "json"
require "digest"
dir=ARGV.fetch(0)
def pinned(file,sha)
  raw=File.read(file)
  raise file unless Digest::SHA256.hexdigest(raw)==sha
  raw
end
claims=JSON.parse(pinned("#{dir}/claims.json","892e89c17c49dacfd17405a9f11d76c1b35b834f6200a062294f98c61212a393"))
parents=pinned("#{dir}/lookup_parents.rbs","38f6865e721ab6833c30d2e3fefaec8179618b19909ddee09adbfabdaa5b9879")
base=pinned("#{dir}/lookup.rbs","5f4af4cc2743c5ed5cb132a63b6f5968c2adaa0aa61de18e1e71706e35fcf887")
families=claims.map.with_index do |c,i|
  root=c["expected"]["receiver"]
  [root,"::ProbeChild#{i}","::ProbeGrandchild#{i}"]
end
def inspect_rows(file,families,claims)
  loader=RBS::EnvironmentLoader.new
  loader.add(path:Pathname(file))
  env=RBS::Environment.from_loader(loader).resolve_type_names
  builder=RBS::DefinitionBuilder.new(env:env)
  names=env.class_decls.keys.to_h{|k|[k.to_s,k]}
  families.each_with_index.flat_map do |rs,i|
    name=claims[i]["site"]["name"]
    rs.filter_map do |receiver|
      m=builder.build_singleton(names.fetch(receiver)).methods[name.to_sym]
      next unless m
      raise name unless m.accessibility==:public && m.method_types.one?
      {receiver:,origin:m.defined_in.to_s,name:,signature:m.method_types.first.to_s}
    end
  end
end
def projection(dir,parents,base,families,claims,kind,drop)
  sig=parents.dup
  families.each_with_index do |(root,child,grand),i|
    sig<<"class #{child} < #{root}\nend\nclass #{grand} < #{child}\nend\n"
    next if i==drop
    owner=claims[i]["site"]["owner"]
    lines=base.lines.slice(i*3,3)
    if kind=="extend"
      sig<<lines.join<<"class #{root}\n  extend #{owner}\nend\n"
    else
      sig<<"class #{root}\n"<<lines[1].sub("def ","def self.")<<"end\n"
    end
  end
  file="#{dir}/#{kind}#{drop}.rbs"
  File.write(file,sig)
  inspect_rows(file,families,claims)
end
%w[extend singleton].each do |kind|
  rows=projection(dir,parents,base,families,claims,kind,5)
  raise unless rows.size==15
  5.times do |i|
    actual=projection(dir,parents,base,families,claims,kind,i)
    raise i.to_s unless actual==rows.reject{|r|families[i].include?(r[:receiver])}
  end
  File.write("#{dir}/#{kind}.json",JSON.generate(rows))
  p [kind,rows.size,rows[10]]
end
