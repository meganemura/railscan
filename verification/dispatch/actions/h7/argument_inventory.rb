require "sigfactory"
require "sigfactory/scarp_project"
require "rbs"
include Sigfactory
root="../dispatch1526/tmp/allbool"
files=JSON.parse(File.read("../dispatch-scarp/tmp/allbool-baseline-on.json"))["files"].select{|f|f["kind"]=="ruby"}
defs=files.flat_map{|f|f["results"].map{|m|m["class_name"].to_s+(m["singleton"] ? "." : "#")+m["method_name"].to_s}}
calls=files.flat_map{|f|ScarpProject.calls_from(f)}
groups=Hash.new{|h,k|h[k]=[]}
calls.each{|c|c.reached.each{|key|groups[key]<<c}}
rows=[]
Dir.glob("#{root}/sig/sigfactory/**/*.rbs").each do |path|
  RBS::Parser.parse_signature(File.read(path)).last.each do |decl|
    next unless decl.respond_to?(:members)
    decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
      id="#{decl.name}#{m.kind==:singleton ? "." : "#"}#{m.name}"
      next unless defs.include?(id)
      m.overloads.each do |o|
        t=o.method_type.type
        next unless t.respond_to?(:required_positionals)
        t.required_positionals.each_with_index do |param,i|
          cs=groups[id]
          values=cs.map{|c|c.arguments.dig(i,1)}
          status=if param.type.to_s!="untyped" then :existing
          elsif cs.empty? then :no_edge
          elsif cs.any?{|c|c.reached.size!=1 || c.kind!="typed" || c.spread} then :uncertain
          elsif values.any?{|v|!v || v.include?("untyped")} then :missing
          elsif values.uniq.one? then :single
          else :multiple end
          rows<<[id,param.name,i,status,values.uniq,cs.size,path.delete_prefix(root+"/"),m.location.start_line]
        end
      end
    end
  end
end
p [files.size,defs.size,rows.size,rows.map{|r|r[3]}.tally]
p rows.select{|r|r[3]==:single}.sort_by{|r|-r[5]}.first(12).map{|r|r.values_at(0,1,4,5)}
File.write(ARGV.fetch(0),JSON.generate(rows))
evidence=rows.select{|r|r[3]==:single && [["::String"],["self"]].include?(r[4])}.map do |id,param,i,*_|
  found=groups.fetch(id)
  selector=id.split(/[.#]/).last
  other=calls.select{|c|c.name==selector && !c.reached.include?(id)}
  sites=found.map{|c|[c.path,c.line,c.name,c.reached,c.arguments[i],c.receiver_type]}
  p [id,param,sites.map{|s|s[4][0]}.tally,other.size,other.count{|c|c.reached.empty?}]
  {id:,param:,i:,sites:,other:other.map{|c|[c.path,c.line,c.kind,c.reached]},verified:false}
end
File.write(ARGV.fetch(0)+".evidence",JSON.pretty_generate(evidence))
