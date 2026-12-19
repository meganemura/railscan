require "prism"
require "digest"
require "json"
root,saved,out = ARGV
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
digests=facts.dig("inputs","files")
def descendants(n,klass)
  result=[]
  n.breadth_first_search { |x| result << x if klass === x; false }
  result
end
def origins(n)
  case n
  when Prism::StatementsNode
    origins(n.body.last)
  when Prism::IfNode
    origins(n.statements)+ (n.subsequent ? origins(n.subsequent) : ["nil"])
  when Prism::ElseNode
    origins(n.statements)
  when Prism::CallNode
    return ["?"] unless Prism::ConstantReadNode === n.receiver && !n.safe_navigation? && !n.block
    case n.name
    when :new then [n.receiver.slice]
    when :find_by then [n.receiver.slice,"nil"]
    else ["?"]
    end
  else ["?"]
  end
end
cache={}
read=lambda do |loc|
  next unless loc && digests[loc["path"]]
  file,line=loc.values_at("path","line")
  defs=cache[file] ||= begin
    src=File.binread("#{root}/#{file}")
    raise unless Digest::SHA256.hexdigest(src)==digests.fetch(file)
    descendants(Prism.parse(src).value,Prism::DefNode)
  end
  defs.find { _1.location.start_line==line }
end
proofs=[]
facts["controllers"].each do |c|
  c["callbacks"].each_with_index do |cb,i|
    next if cb["conditional"] || !cb["only"]
    loc=c["defined"][cb["method"]]
    body=read.call(loc)&.body
    next unless Prism::StatementsNode === body
    assign,cond,*tail=body.body
    next unless Prism::InstanceVariableWriteNode === assign && Prism::IfNode === cond
    var=assign.name
    next unless cond.predicate.slice=="#{var}.nil?" && !cond.subsequent
    *prefix,halt,ret=cond.statements.body
    next unless prefix.all? { Prism::InstanceVariableWriteNode === _1 && Prism::StringNode === _1.value } && Prism::CallNode === halt && !halt.receiver && halt.name==:render &&
      !halt.block && Prism::ReturnNode === ret && ret.slice=="return false"
    types=origins(assign.value).uniq
    next unless types.include?("nil") && types.size==2
    type=(types-["nil"]).first
    next unless facts["models"].any? { _1["name"]==type }
    next unless descendants(body,Prism::InstanceVariableWriteNode).count { _1.name==var }==1
    next if body.breadth_first_search { |x| Prism::ReturnNode === x && x!=ret }
    (cb["only"]-cb["except"]).each do |entry|
      next unless c["actions"].include?(entry)
      suffix=c["callbacks"].drop(i+1).select { |h| (!h["only"] || h["only"].include?(entry)) && !h["except"].include?(entry) }
      next if suffix.any? { _1["conditional"] }
      witnesses=(suffix.map { _1["method"] }+[entry]).map do |name|
        pos=c["defined"][name]
        method=read.call(pos)
        next unless method && method.name.to_s==name
        next if method.breadth_first_search { |x| x.type.to_s.start_with?("instance_variable_") && x.type!=:instance_variable_read_node && x.respond_to?(:name) && x.name==var }
        [name,pos,digests[pos["path"]]]
      end
      next unless witnesses.all?
      action=read.call(c["defined"][entry])
      sites=descendants(action,Prism::CallNode).filter_map do |call|
        next unless Prism::ConstantReadNode === call.receiver && call.arguments&.arguments&.one? && call.arguments.arguments.first.slice==var.to_s
        next unless facts["models"].any? { _1["name"]==call.receiver.slice && _1["scopes"].include?(call.name.to_s) }
        [call.location.start_line,call.slice,call.arguments.arguments.first.location.end_offset]
      end
      proofs << {owner:c["name"],entry:,var:,type:,loc:,sha:digests[loc["path"]],guard:cond.slice,origins:assign.value.slice,witnesses:,sites:}
    end
  end
end
p proofs.map { _1.values_at(:owner,:entry,:type,:sites) }
File.write(out,JSON.pretty_generate({proofs:,boot:Digest::SHA256.file("#{saved}/full/facts.json").hexdigest,verified:false,assumptions:["ordinary callback order and performed? semantics; no bypass, prepend, hidden ivar writes, indirect mutation or response reset",
  "standard new and find_by; unsaved record is possible; no id or persistence guarantee"]}))
