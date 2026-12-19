require_relative "cache_store_paths"
prior,manifest,out,*ids=ARGV
raise unless Digest::SHA256.file(prior+"-methods.json").hexdigest=="393ab510fc879c2a007bf5a7e2e6250da82b3f38d41a9af3be6d0500687e42e9" && Digest::SHA256.file(manifest).hexdigest=="b097feed5c74e5edf28751a3eb406c77c2284bbbe864970c31ce33b69abe7ca9"
raise if File.exist?(out) || ids.empty?
data=JSON.parse(File.read(prior+"-methods.json"))
impact=JSON.parse(File.read(manifest))
raise unless impact["boot"]==data["boot"]
keys=ids.flat_map { impact["impact"].fetch(_1) }.uniq
table=data["methods"].to_h { [_1["key"],_1] }
seen=[]
updates={}
data["signatures"].each do |path,sha|
  src=File.read("#{prior}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==sha
  next unless keys.any? { src.include?("def #{_1[1] ? "self." : ""}#{_1.last}:") }
  spans=[]
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      key=[decl.name.to_s,m.kind==:singleton,m.name.to_s]
      next unless keys.include?(key)
      raise unless m.overloads.size==1 && !seen.include?(key)
      mt=m.overloads.first.method_type.type
      dest=table.fetch(key)
      if m.name==:perform
        arg=mt.required_positionals.fetch(0)
        raise unless dest["params"].fetch(arg.name.to_s)
        dest["params"][arg.name.to_s]=false
        loc=arg.type.location
      else
        raise unless dest["result"]
        dest["result"]=false
        loc=mt.return_type.location
      end
      raise if loc.source=="untyped"
      spans << [loc.start_pos,loc.end_pos]
      seen << key
    end
  end
  next if spans.empty?
  spans.sort.reverse_each { |a,b| src[a...b]="untyped" }
  RBS::Parser.parse_signature(src)
  updates[path]=src
end
raise unless keys.size==seen.size
FileUtils.cp_r(prior,out)
updates.each do |path,src|
  File.write("#{out}/#{path}",src)
  data["signatures"][path]=Digest::SHA256.hexdigest(src)
end
File.write(out+"-methods.json",JSON.generate(data))
File.write(out+".json",JSON.pretty_generate({prior:,ids:,seen:,verified:false,rename:false}))
p seen.size
