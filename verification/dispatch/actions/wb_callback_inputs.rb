require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
names=%i[allow_read_only_token_access allow_unauthenticated_access require_unauthenticated_access]
calls=Hash.new{|h,k|h[k]=[]}
paths.grep(/\.rb$/).each do |path|
  src=File.read(root+"/"+path)
  next unless names.any?{|k|src.include?(k.to_s)}
  tree=Prism.parse(src)
  raise unless tree.success?
  q=[tree.value]
  until q.empty?
    n=q.pop
    q.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && names.include?(n.name)
    raise if n.receiver
    args=n.arguments&.arguments||[]
    kind=if args.empty?
      :empty
    elsif args.size==1 && args.first.slice=="**options"
      raise unless n.name==names[1] && path.end_with?("/authentication.rb")
      :forward
    else
      raise unless args.one? && args.first.elements.one?
      a=args.first.elements.first
      raise unless a.key.slice=="only:"
      if Prism::SymbolNode===a.value
        :symbol
      else
        raise unless Prism::ArrayNode===a.value && a.value.elements.all?{|e| Prism::SymbolNode===e}
        :array
      end
    end
    calls[n.name]<<[path,n.location.start_offset,kind]
  end
end
raise unless names.map{|k|calls[k].map(&:last).tally}==[{symbol:5,array:1},{empty:6,symbol:2,array:2,forward:1},{array:1}]
FileUtils.cp_r(base,out)
file=out+"/authentication/class_methods.rbs"
rbs=File.read(file)
names.each_with_index do |name,i|
  next if hold.include?("dsl") || (i>0 && hold.include?("forward"))
  type=i==2 ? "::Array[::Symbol]" : "(::Symbol | ::Array[::Symbol])"
  raise unless rbs.sub!("def #{name}: (**untyped options)", "def #{name}: (**#{type} options)")
end
RBS::Parser.parse_signature(rbs)
File.write(file,rbs)
file=out+"/active_storage_authorization.rbs"
rbs=File.read(file)
blob="::ActiveStorage::Blob"
routes=[
 ["blob_for_authorization","} -> untyped","} -> #{blob}?",%w[redirect]],
 ["readable?","untyped blob","#{blob}? blob",%w[redirect disk]],
 ["readable?","} -> untyped","} -> bool",%w[redirect disk predicate]],
 ["owning_books_of","untyped blob","#{blob} blob",%w[redirect disk predicate variant]]]
routes.each do |name,from,to,deps|
  next if hold.intersect?(deps)
  raise unless rbs.sub!(/def #{Regexp.escape(name)}: .*$/){|s| s.sub(from,to) or raise}
end
RBS::Parser.parse_signature(rbs)
File.write(file,rbs)
File.write(out+".json",JSON.pretty_generate({boot:,calls:,routes:,hold:,verified:false,rename:false,
  requires:["closed reviewed callback entries and stable concern dispatch","only keyword values, not arbitrary keyword acceptance","redirect ivar Blob or nil","disk override find_by Blob or nil","standard present? and any?","variant belongs_to intact on recursion"],
  invalidate:"regenerate after any boot/source/association change; HOLD contract keys"}))
