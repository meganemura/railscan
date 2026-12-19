require "json"
require "prism"
require "digest"
out=ARGV.fetch(0)
evidence=[]
proofs=[]
blocked=Hash.new(0)
total=0
pos=->(n){{"line"=>n.location.start_line,"column"=>n.location.start_column}}
baseline=JSON.parse(File.read("#{out}/predicate.json"))["files"].select{|f|f["kind"]=="ruby"}.to_h{|f|[f["path"],f.fetch("calls")]}
JSON.parse(File.read(ARGV[1] || "#{out}/predicate.json"))["files"].each do |file|
  next unless file["kind"]=="ruby"
  calls=file.fetch("calls")
  reads=baseline.fetch(file["path"]).select{|c|c.dig("receiver","node")=="ivar" && c["receiver_type"]=="untyped"}
  total+=reads.size
  next if reads.empty?
  path=file["path"]
  source=File.read("#{out}/#{path}")
  ast=Prism.parse(source)
  raise unless ast.success?
  sites=[]
  ast.value.breadth_first_search do |node|
    next false unless Prism::StatementsNode===node
    node.body.each_cons(2) do |write,stmt|
      next unless Prism::InstanceVariableWriteNode===write
      call=stmt
      call=call.value if Prism::LocalVariableWriteNode===call || Prism::InstanceVariableWriteNode===call
      call=call.predicate if Prism::IfNode===call || Prism::UnlessNode===call
      next unless Prism::CallNode===call
      call=call.receiver while Prism::CallNode===call.receiver
      recv=call.receiver
      next unless Prism::InstanceVariableReadNode===recv && recv.name==write.name
      use=reads.select{|r|r["start"]==pos[recv] && r["method_name"]==call.name.to_s}
      next unless use.one?
      assignments=Array(file["assignments"]).select{|a|a["start"]==pos[write] && a["name"]==write.name.to_s}
      next unless assignments.one?
      a=assignments.first
      type=a["type"]
      next if a["untyped_branch"] || a["chosen_by_untyped"]
      rhs=write.value
      next unless Prism::CallNode===rhs && !rhs.block && !rhs.safe_navigation?
      origins=calls.select{|r|r["start"]==pos[rhs] && r["method_name"]==rhs.name.to_s}
      unless origins.one? && origins.first["kind"]=="typed" && origins.first["return_type"]==type
        blocked[:origin]+=1
        next
      end
      case type
      when /\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/
        parts=[type]
      when /\A\((::[A-Z]\w*) & (::[A-Z]\w*::_Unsaved)\)\z/
        parts=[$1,$2]
      else
        blocked[:shape]+=1
        next
      end
      sites<<[recv.location.start_offset,recv.name,*parts].join("\t")
      evidence<<{path:,digest:Digest::SHA256.hexdigest(source),a:,origin:origins.first,read:use.first}
    end
    false
  end
  proofs<<[path,*sites].join("\n")+"\n\n"+source unless sites.empty?
end
p [total,evidence.size,proofs.size,blocked]
File.write("#{out}/local.tsv",proofs.join("\0"))
File.write("#{out}/local.json",JSON.pretty_generate({total:,evidence:,blocked:,verified:false}))
