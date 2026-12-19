require_relative "forward_catalog"
app,base,cut,out=ARGV
src=pin("#{app}/app/models/leaf.rb","6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca")
raise unless src.lines.map(&:strip).include?("delegate :searchable_content, to: :leafable")
ts=pin("#{app}/app/models/leafable.rb","68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903")[/TYPES = %w\[([^\]]+)\]/,1].split
def decode(t)
  case t
  when RBS::Types::Optional then decode(t.type)+["nil"]
  when RBS::Types::Union then t.types.flat_map{|x|decode(x)}
  when RBS::Types::ClassInstance
    raise unless t.args.empty? && t.name.to_s.match?(/\A::[A-Z][A-Za-z]+\z/)
    [t.name.to_s.delete_prefix("::")]
  else raise t.to_s
  end
end
def read_methods(root)
  b,n=builder(root)
  lambda do |klass,key,origin|
    m=b.build_instance(n.fetch("::"+klass)).methods.fetch(key)
    raise unless bound(m,"::"+origin) && m.method_types.one?
    t=m.method_types.first
    f=t.type
    raise unless f.required_positionals.empty? && f.trailing_positionals.empty? &&
      f.required_keywords.empty? && !t.block&.required
    f.return_type
  end
end
read=read_methods(base)
raise unless decode(read.call("Leaf",:leafable,"Leaf::_Record"))==ts+["nil"]
Dir.mkdir(out)
proof=File.read("#{__dir__}/RoleDispatch.lean")+"\nopen RoleDispatch\n"
deps={}
%i[searchable_content fingerprintable_content].each do |k|
  cs=ts.map do |c|
    o=k==:searchable_content && c=="Picture" ? "Leafable" : c
    ret=decode(read.call(c,k,o))
    deps["#{c}##{k}"]=[o,ret]
    "(#{c.to_json},#{ret.to_json})"
  end
  result=k==:searchable_content ? decode(read.call("Leaf",k,"Leaf::_Record")) : ["String"]
  check=lambda{|xs,ys| "check #{ts.to_json} [#{xs.join(",")}] #{ys.to_json}"}
  proof<<"theorem #{k} : #{check[cs,result]} = true := by decide\n"
  cs.each_index{|i| proof<<"example : #{check[cs.values_at(*((0...cs.size).to_a-[i])),result]} = false := by decide\n"}
  proof<<"example : #{check[cs,["String"]]} = false := by decide\n" if k==:searchable_content
end
File.write("#{out}/deps.json",JSON.generate(deps))
File.write("#{out}/Check.lean",proof)
FileUtils.cp("#{__dir__}/RoleState.lean",out)
Dir.chdir(out) do
  abort unless system("lean","-o","RoleState.olean","RoleState.lean")
  abort unless system({"LEAN_PATH"=>Dir.pwd},"lean","Check.lean")
end
stale=read_methods(cut)
raise unless RBS::Types::Bases::Any===stale.call("Leaf",:leafable,"Leaf::_Record")
raise unless decode(stale.call("Leaf",:searchable_content,"Leaf::_Record"))==["String","nil"]
FileUtils.cp_r("#{cut}/sig",out)
file="#{out}/sig/leaf.rbs"
s=File.read(file)
pattern=/^(  def searchable_content: .* -> )::String\?$/
raise unless s.scan(pattern).one?
File.write(file,s.sub(pattern){$1+"untyped"})
raise unless RBS::Types::Bases::Any===read_methods(out).call("Leaf",:searchable_content,"Leaf::_Record")
puts "2 accepted, 7 rejected, 1 dependent return withdrawn"
