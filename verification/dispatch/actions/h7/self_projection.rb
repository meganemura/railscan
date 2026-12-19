require "json"
require "prism"
require "rbs"
require "digest"
rows=JSON.parse(File.read(ARGV.fetch(0)))
edges=JSON.parse(File.read(ARGV.fetch(0)+".evidence"))
out=ARGV.fetch(1)
def bind(path,line,name,index)
  source=File.read("tmp/allbool/#{path}")
  found=[]
  walk=lambda do |n,parents|
    if Prism::CallNode===n && n.name.to_s==name && n.message_loc&.start_line==line
      arg=n.arguments&.arguments&.at(index)
      context=parents.select{|p|[:class_node,:module_node,:def_node,:singleton_class_node,:block_node,:lambda_node].include?(p.type)}
      next found.push(nil) unless Prism::SelfNode===arg
      owner=context.first
      next found.push(nil) unless owner.is_a?(Prism::ClassNode) && owner.constant_path.is_a?(Prism::ConstantReadNode)
      case context.map(&:type)
      when [:class_node,:def_node]
        next found.push(nil) if context.last.receiver
        entry=context.last.name
      when [:class_node,:lambda_node]
        fn=context.last
        macro=parents[parents.index(fn)-2]
        next found.push(nil) unless ENV["CONTEXT"]=="callbacks" && owner.superclass&.slice=="ApplicationRecord" &&
          Prism::CallNode===macro && !macro.receiver && [:after_create,:after_create_commit].include?(macro.name) &&
          macro.arguments.arguments==[fn] && !fn.parameters && owner.body.body.include?(macro)
        entry=["active_record_instance_callback",macro.name,macro.location.start_offset]
      when [:class_node,:def_node,:block_node]
        block=context.last
        send_node=parents[parents.index(block)-1]
        next found.push(nil) unless ENV["CONTEXT"] && !context[1].receiver &&
          Prism::CallNode===send_node && send_node.block==block && send_node.name==:reject! &&
          Prism::LocalVariableReadNode===send_node.receiver
        entry=["assume_Array_reject!_ordinary_yield",context[1].name,send_node.location.start_offset]
      else
        found<<nil
        next
      end
      found<<["::#{context.first.constant_path.name}",entry,path,n.location.start_offset,n.location.end_offset,Digest::SHA256.hexdigest(source)]
    end
    n.compact_child_nodes.each{|child|walk.call(child,parents+[n])}
  end
  tree=Prism.parse(source)
  raise path unless tree.success?
  walk.call(tree.value,[])
  found.first if found.one?
end
proof=[]
rows.select{|r|r[3]=="single" && r[4]==["self"]}.group_by{|r|r[6]}.each do |path,group|
  file="#{out}/#{path}"
  lines=File.readlines(file)
  group.each do |id,param,index,_,_,_,_,line|
    edge=edges.find{|e|e["id"]==id && e["i"]==index}
    sites=edge.fetch("sites").map do |src,ln,name,targets,arg,_|
      bind(src,ln,name,index) if targets==[id] && arg.last=="self" && id.end_with?("##{name}",".#{name}")
    end
    next if sites.empty?
    # Retain potential extra targets. Every additional edge must also supply self.
    edge.fetch("other").each do |src,ln,status,targets|
      sites << (bind(src,ln,edge["sites"].first[2],index) if ENV["CONTEXT"] && status=="typed" && targets.one?)
    end
    next if sites.include?(nil)
    types=sites.map(&:first).uniq.sort
    next if types.include?(ENV["HOLD"])
    type=types.size==1 ? types.first : "(#{types.join(" | ")})"
    old=lines.fetch(line-1)
    pattern=/\buntyped #{Regexp.escape(param)}\b/
    raise old unless old.scan(pattern).size==1
    lines[line-1]=old.sub(pattern,"#{type} #{param}")
    proof<<[id,param,type,sites]
  end
  RBS::Parser.parse_signature(lines.join)
  File.write(file+".new",lines.join)
  File.rename(file+".new",file)
end
p proof.map{|r|r.take(3)}
File.write("#{out}/self.json",JSON.pretty_generate({proof:,requires:%w[closed_entries stable_lookup ordinary_instance_entry no_unmodeled_rebinding callback_registration_and_receiver_identity Array_reject_yield_if_used],verified:false}))
