require "json"
require "rbs"
require "fileutils"
root,delta,out=ARGV
raise if File.exist?(out)
rows=JSON.parse(File.read(delta)).fetch("delta").map(&:last).select{|x|x["type"]}
index=rows.to_h{|x| [x.values_at("owner","method","parameter"),x.fetch("type")]}
raise unless index.size==rows.size
seen={}
edits={}
Dir.glob("**/*.rbs",base:root).each do |path|
  src=File.read(File.join(root,path))
  next unless index.keys.any?{|o,m,_|src.include?(o) && src.include?("def "+m+":")}
  locs=[]
  RBS::Parser.parse_signature(src).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      next unless m.kind==:instance
      m.overloads.each do |o|
        f=o.method_type.type
        args=f.required_positionals+f.optional_positionals+f.trailing_positionals
        pairs=args.map{|a|[a.name,a]}+f.required_keywords.to_a+f.optional_keywords.to_a
        pairs.each do |name,a|
          k=[decl.name.to_s,m.name.to_s,name.to_s]
          next unless index.key?(k)
          raise k.inspect if seen.key?(k)
          loc=a.type.location
          seen[k]=loc.source
          locs<<[loc.start_pos,loc.end_pos,ENV["RESTORE"] ? "("+index.fetch(k)+")" : "untyped"]
        end
      end
    end
  end
  next if locs.empty?
  locs.sort.reverse_each{|l,r,s|src[l...r]=s}
  RBS::Parser.parse_signature(src)
  edits[path]=src
end
raise (index.keys-seen.keys).inspect unless index.keys.sort==seen.keys.sort
edits.each{|path,src|dest=File.join(out,path);FileUtils.mkdir_p(File.dirname(dest));File.write(dest,src)}
p [seen.size,seen.values.count("untyped"),edits.size]
