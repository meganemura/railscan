require_relative "forward_catalog"
app,base,out=ARGV
types=JSON.parse(pin("#{base}/roles.json","27a7c3210dbb798d2a16ac37bca16eba498e06d5f1d08159a78f9ee6b2451088"))["rows"].map{|x|x["types"]}.uniq
raise unless types.one?
domain=types.first
pins=DATA.readlines.to_h{|l|sha,path=l.split;[path,sha]}
pins.each{|path,sha|pin("#{app}/#{path}",sha)}
press=[]
build=[]
writes=[]
files={}
Dir.glob("#{app}/{app,lib}/**/*.rb").sort.each do |path|
  rel=path.delete_prefix(app+"/")
  files[rel]=Digest::SHA256.file(path).hexdigest
  t=Prism.parse_file(path)
  raise path unless t.success?
  xs=[t.value]
  xs.each{|x|xs.concat x.compact_child_nodes}
  xs.each do |x|
    site=[rel,x.location.start_line]
    case x
    when Prism::CallNode
      raise x.slice if %i[leafable= leafable_type= leafable_id=].include?(x.name)
      next unless x.name==:press
      arg=x.arguments.arguments.first
      raise x.slice unless pins[rel] && Prism::CallNode===arg
      if arg.name==:new
        raise unless Prism::ConstantReadNode===arg.receiver
        build<<[site,arg.receiver.slice]
      else
        raise unless arg.slice=="new_leafable" && x.slice=="@book.press new_leafable, leaf_params"
      end
      press<<site
    when Prism::DefNode
      next unless x.name==:new_leafable
      raise unless pins[rel] && x.body.body.one?
      ctor=x.body.body.first
      if ctor.name==:new
        raise unless Prism::ConstantReadNode===ctor.receiver && ctor.arguments.slice=="leafable_params"
        build<<[site,ctor.receiver.slice]
      else
        raise unless ctor.slice.start_with?("raise NotImplementedError")
      end
    when Prism::AssocNode
      next unless Prism::SymbolNode===x.key && %w[leafable leafable_id leafable_type].include?(x.key.unescaped)
      raise unless pins[rel] && x.key.unescaped=="leafable" && %w[leafable new_leafable].include?(x.value.slice)
      writes<<[site,x.value.slice]
    end
  end
end
raise unless [press.size,build.size,writes.size]==[3,5,4]
raise unless build.map(&:last).uniq.sort==domain.sort
Dir.mkdir(out)
%w[RoleState DelegateJoin].each{|name|FileUtils.cp("#{__dir__}/#{name}.lean",out)}
proof=File.read("#{__dir__}/RoleFlow.lean")
proof<<"\nopen RoleFlow RoleState\n"
names=build.map(&:last)
raise unless (names+domain).all?{|s|s.match?(/\A[A-Z][A-Za-z]+\z/)}
proof << <<~LEAN
  def roots := #{names.to_json}
  def listed := #{domain.to_json}
  example : roots.filterMap some ⊆ listed := by decide
  example : ¬ ("Unknown" :: roots).filterMap some ⊆ listed := by decide
  theorem modelFlow {h u : Heap} {s : State} (k : Nat)
      (init : Valid (roots.filterMap some) h)
      (trace : Reach roots some h u)
      (bind : s.target = kind (u k))
      (tag : Member listed s.discriminator)
      (aligned : Aligned s) : Good listed s :=
    bridge init trace (by decide) k bind tag aligned
  #print axioms modelFlow
LEAN
File.write("#{out}/Check.lean",proof)
Dir.chdir(out) do
  %w[RoleState DelegateJoin].each{|n|abort unless system("lean","-o","#{n}.olean","#{n}.lean")}
  abort unless system({"LEAN_PATH"=>Dir.pwd},"lean","Check.lean")
end
File.write("#{out}/edges.json",JSON.generate({files:,press:,build:,writes:,
  assumes:"only represented edges, no hidden writes or nonstandard dup; persisted roots covered; discriminator and target aligned"}))
__END__
613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6  app/controllers/leafables_controller.rb
e46d0cbb0ac6a7dcee2547288eb2c41d2b8d651ca4390eb6298caf07eafef1c2  app/controllers/pages_controller.rb
2e589f689277e251406d2aa85d82da6923553a55134215e61d7fefadfdddee35  app/controllers/pictures_controller.rb
cb341299b15695b455670998da1228c02a0044eb6e345b4edf2c97e786e74dd8  app/controllers/sections_controller.rb
f4a1589e01e4eca54021c987a2d6801139aa61159fa5b07fb79861c91aa3e371  app/models/leaf/editable.rb
d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329  app/models/book.rb
e8b29470c36c472835b2805862e59aae6efb6c1ef04a7b8ac66d19a2c1c63756  app/models/demo_content.rb
