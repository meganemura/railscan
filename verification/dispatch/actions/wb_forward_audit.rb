require "json"
require "rbs"
tsv,dir,out=ARGV
raise if File.exist?(out)
slots=File.readlines(tsv,chomp:true).map{|l|l.split("\t")}
raise unless slots.size==943
results=slots.select{|_,_,_,s,_|s=="result"}.to_h{|owner,cls,m,_,t|[owner+(cls=="true" ? "." : "#")+m,t]}
includes=[]
edges=[]
Dir[dir+"/**/*.rbs"].each do |path|
  RBS::Parser.parse_signature(File.read(path)).last.each do |d|
    next unless d.respond_to?(:members)
    d.members.each do |m|
      if m.is_a?(RBS::AST::Members::Include) && m.name.to_s.include?("::_")
        includes<<[d.name.to_s,m.name.to_s]
      end
      next unless m.is_a?(RBS::AST::Members::MethodDefinition)
      m.annotations.each do |a|
        target=a.string.delete_prefix("forwards_to: ")
        next if target==a.string
        source=results[target]
        type=m.overloads.one? ? m.overloads.first.method_type.type.return_type.to_s : nil
        status=if !source || !type then :unresolved
               elsif source==type then :same
               elsif type=="untyped" then :stale_candidate
               else :review end
        edges<<[d.name.to_s,m.name,target,source,type,status]
      end
    end
  end
end
File.write(out,JSON.pretty_generate({includes:,edges:}))
p [includes.map{|_,n|n.split("::").last}.tally,edges.size,edges.map{|e|e[2]}.uniq.size,edges.map(&:last).tally]
p edges.select{|e|e.last==:stale_candidate}.map{|e|e[2]}.uniq.first(8)
