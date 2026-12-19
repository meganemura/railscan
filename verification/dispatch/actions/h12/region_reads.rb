require_relative "self_effects"
require "json"
require "prism"
require "digest"
out=ARGV.fetch(0)
rows=[]
proofs=[]
held=ENV["HOLD"]
pos=->(n){{"line"=>n.location.start_line,"column"=>n.location.start_column}}
baseline=JSON.parse(File.read("#{out}/predicate.json"))["files"].select{|f|f["kind"]=="ruby"}.to_h{|f|[f["path"],f.fetch("calls")]}
JSON.parse(File.read(ARGV[1] || "#{out}/predicate.json"))["files"].each do |file|
  next unless file["kind"]=="ruby"
  path=file.fetch("path")
  calls=file.fetch("calls")
  reads=baseline.fetch(file["path"]).select{|c|c.dig("receiver","node")=="ivar" && c["receiver_type"]=="untyped"}
  next if reads.empty?
  source=File.read("#{out}/#{path}")
  pin=Digest::SHA256.hexdigest(source)
  ast=Prism.parse(source)
  raise unless ast.success?
  sites=[]
  effects=SelfEffects.new(ast.value)
  ast.value.breadth_first_search do |node|
    next false unless Prism::DefNode===node && !node.receiver && Prism::StatementsNode===node.body
    node.body.body.each_with_index do |write,i|
      next unless Prism::InstanceVariableWriteNode===write
      rhs=write.value
      next unless Prism::CallNode===rhs && !rhs.block && !rhs.safe_navigation?
      origins=calls.select{|c|c["start"]==pos[rhs] && c["method_name"]==rhs.name.to_s}
      next unless origins.one? && origins.first["kind"]=="typed"
      type=origins.first["return_type"]
      assignment=Array(file["assignments"]).select{|a|a["start"]==pos[write] && a["name"]==write.name.to_s}
      next unless assignment.one? && !assignment.first["untyped_branch"] && !assignment.first["chosen_by_untyped"] && assignment.first["type"]==type
      parts=case type
      when /\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/ then [type]
      when /\A\((::[A-Z]\w*) & (::[A-Z]\w*::_Unsaved)\)\z/ then [$1,$2]
      else next
      end
      node.body.body.drop(i+1).each do |stmt|
        break if stmt.breadth_first_search{|n|n.type.to_s.start_with?("instance_variable") && !n.is_a?(Prism::InstanceVariableReadNode) && n.respond_to?(:name) && n.name==write.name}
        visit=lambda do |n|
          next if %i[block_node lambda_node def_node class_node module_node singleton_class_node].include?(n.type)
          if Prism::CallNode===n && Prism::InstanceVariableReadNode===n.receiver && n.receiver.name==write.name
            use=reads.select{|r|r["start"]==pos[n.receiver] && r["method_name"]==n.name.to_s}
            if use.one?
              deps=["no_indirect_rebinding","stable_lookup","no_async_write","#{path}##{node.name}"]
              effect=effects.between(node.body,write.location.end_offset,n.receiver.location.start_offset,write.name)
              valid=!deps.include?(held) && effect[:hits].empty?
              rows<<{path:,pin:,method:node.name,write:assignment.first,origin:origins.first,read:use.first,deps:,valid:,effect:}
              sites<<[n.receiver.location.start_offset,write.name,*parts].join("\t") if valid
            end
          end
          n.compact_child_nodes.each{|child|visit.call(child)}
        end
        visit.call(stmt)
      end
    end
    false
  end
  raise unless sites.uniq.size==sites.size
  proofs<<[path,*sites].join("\n")+"\n\n"+source unless sites.empty?
end
p [rows.size,proofs.size,rows.map{|r|r[:method]}.tally]
File.write("#{out}/region.tsv",proofs.join("\0"))
File.write("#{out}/region.json",JSON.pretty_generate({rows:,held:,verified:false}))
