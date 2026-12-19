require "prism"
require "json"
require "digest"
root,report,out=ARGV
rows=[]
effects=[]
pins={}
JSON.parse(File.read(report))["files"].each do |file|
  next unless file["kind"]=="ruby"
  path=file["path"]
  source=File.read(File.join(root,path))
  pins[path]=Digest::SHA256.hexdigest(source)
  ast=Prism.parse(source)
  raise path unless ast.success?
  reads=file["calls"].select{|c|c["method_decls"]==["::ActionController::Parameters#[]"]}
  seen=[]
  walk=lambda do |n,scope,parent|
    scope=[n.name,n.location.start_line] if Prism::DefNode===n
    if Prism::CallNode===n
      pos={"line"=>n.location.start_line,"column"=>n.location.start_column}
      if n.name==:params && !n.receiver
        direct=Prism::CallNode===parent && parent.receiver.equal?(n)
        effects<<[path,scope,pos,direct ? parent.name : :escape] unless direct && parent.name==:[]
      elsif n.name==:[]
        finish={"line"=>n.location.end_line,"column"=>n.location.end_column}
        candidates=reads.select{|r|r["start"]==pos && r["end"]==finish}
        if candidates.one?
          seen<<candidates.first
          decl=file["calls"].select{|r|r["start"]==pos && r["method_name"]=="params"}.flat_map{|r|Array(r["method_decls"])}
          direct=Prism::CallNode===n.receiver && !n.receiver.receiver && n.receiver.name==:params && decl==["::ActionController::StrongParameters#params"]
          rows<<[path,scope,pos,n.slice,direct,Prism::CallNode===parent && parent.receiver.equal?(n) ? parent.name : parent.type]
        end
      end
    end
    n.compact_child_nodes.each{|child|walk.call(child,scope,n)}
  end
  walk.call(ast.value,nil,nil)
  raise [path,reads.size,seen.size].inspect unless reads.tally==seen.tally
end
p [rows.size,rows.map{|r|r.take(2)}.uniq.size,rows.map{|r|r[4]}.tally,effects.map(&:last).tally]
File.write(out,JSON.pretty_generate({pins:,rows:,effects:,verified:false}))
