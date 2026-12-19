require "prism"
require "json"
require "digest"
module Shell290
  module_function
  def proof(d)
    return unless Prism::DefNode===d && !d.receiver && Prism::StatementsNode===d.body
    stmts=d.body.body
    return unless stmts.size==2
    write,read=stmts
    return unless Prism::LocalVariableWriteNode===write && Prism::LocalVariableReadNode===read && read.name==write.name
    return unless Prism::ArrayNode===write.value
    return unless d.parameters.nil? || d.parameters.compact_child_nodes.all?{|p|Prism::RequiredParameterNode===p}
    # The entire literal is evaluated before the unconditional replacement.
    # Reject alternate returns, captured bindings and non-local control.
    return if write.value.breadth_first_search do |n|
      case n
      when Prism::ArrayNode,Prism::ArgumentsNode,Prism::LocalVariableReadNode,
           Prism::InstanceVariableReadNode,Prism::IntegerNode,Prism::SymbolNode,
           Prism::StringNode,Prism::NilNode,Prism::SplatNode then false
      when Prism::CallNode then n.block || !n.receiver || %i[eval binding].include?(n.name)
      else true
      end
    end
    {local:read.name,write:write.location.start_offset,read:read.location.start_offset,
     outer:"::Array",element:nil,requires:%w[source_match ordinary_frame no_binding_escape normal_return]}
  end
end
if $0==__FILE__
  ["x=[a[0]];x","x=[a[0]];x=nil;x","x=[a[0]] if a;x","x=[a.map{return 2}];x","x=[a[0]];y","x=[a[0]];x rescue nil","x=[eval('return 1')];x"].each_with_index do |body,i|
    d=Prism.parse("def f(a);#{body};end").value.statements.body.first
    raise body unless !!Shell290.proof(d)==i.zero?
  end
  report=File.binread(ARGV.fetch(0))
  rows=JSON.parse(report).fetch("files").flat_map do |f|
    next [] unless f["kind"]=="ruby"
    src=File.read(f.fetch("path"))
    tree=Prism.parse(src)
    raise unless tree.success?
    sha=Digest::SHA256.hexdigest(src)
    defs=Hash.new{|h,k|h[k]=[]}
    tree.value.breadth_first_search do |n|
      defs[[n.location.start_line,n.name.to_s]]<<n if Prism::DefNode===n
      false
    end
    f.fetch("results").map do |r|
      key=[r.dig("start","line"),r["method_name"]]
      candidates=defs[key]
      cert=Shell290.proof(candidates.first) if candidates.one? && !r["singleton"] && r["returns"]==[]
      status=if !cert then :unsupported
             elsif r["body_type"]!="::Array[untyped]" then :other_type
             elsif r["untyped_branch"] && !r["chosen_by_untyped"] then :outer_only
             else :already end
      {path:f["path"],sha:,key:,cert:,status:}
    end
  end
  File.write("shell290.json",JSON.generate({report:Digest::SHA256.hexdigest(report),rows:}))
  p rows.map{|r|r[:status]}.tally
end
