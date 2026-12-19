require "prism"
require "rbs"
require "json"
require "digest"
require "fileutils"

module ReaderExits
  module_function
  def exits(n,uses,params)
    case n
    when Prism::IfNode
      exits(n.statements,uses,params)+exits(n.subsequent,uses,params)
    when Prism::ElseNode then exits(n.statements,uses,params)
    when Prism::StatementsNode then exits(n.body.last,uses,params)
    when Prism::IntegerNode then ["::Integer"]
    when Prism::SymbolNode then ["::Symbol"]
    when Prism::StringNode then ["::String"]
    when Prism::FalseNode,Prism::TrueNode then ["bool"]
    when nil,Prism::NilNode then ["nil"]
    when Prism::LocalVariableReadNode then [params[n.name]]
    when Prism::CallNode
      type={to_i:"::Integer",to_sym:"::Symbol",to_s:"::String"}[n.name]
      return [nil] unless type && n.receiver && !n.arguments && !n.block
      uses << [n.location.start_offset,n.name]
      n.safe_navigation? ? [type,"nil"] : [type]
    else [nil]
    end
  end

  def indirect_name(n)
    return unless Prism::CallNode===n && %i[send __send__ public_send method public_method alias_method].include?(n.name)
    a=n.arguments&.arguments&.first
    a.unescaped if Prism::SymbolNode===a || Prism::StringNode===a
  end

  def literal_edges(target,syntax,rows)
    refs=syntax.fetch(target.split("#").last,[])
    return unless refs.any? && refs.all? { |_,c| c.arguments&.arguments&.one? && Prism::StringNode===c.arguments.arguments.first }
    evidence=rows.select { _1["site"].last==target.split("#").last }
    return unless evidence.all? { _1["candidates"]==[target] && _1["hold"].empty? }
    spans=evidence.map do |e|
      path,_,a,b=e["site"]
      [path,a["line"],a["column"],b["line"],b["column"]]
    end
    expected=refs.map { |path,c| l=c.location; [path,l.start_line,l.start_column,l.end_line,l.end_column] }
    spans if spans.sort==expected.sort && spans.uniq.size==spans.size
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,run,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  evidence=JSON.parse(File.read(index))
  raise unless data["boot"]==evidence["boot"]
  table=data["methods"].to_h { [_1["key"],_1] }
  wanted=evidence["methods"].select { _1["cause"]=="reader" }.map { _1["key"] }
  sources=JSON.parse(File.read("#{run}/sources.json"))
  calls=Hash.new { |h,k| h[k]=[] }
  classes=Hash.new { |h,k| h[k]=[] }
  indirect=[]
  sources.each do |path,sha|
    file="#{root}/#{path}"
    raise path unless Digest::SHA256.file(file).hexdigest==sha
    tree=Prism.parse_file(file)
    raise unless tree.success?
    tree.value.breadth_first_search do |n|
      ref=ReaderExits.indirect_name(n)
      indirect << ref if ref
      calls[n.name.to_s] << [path,n] if Prism::CallNode===n
      false
    end
    tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
      classes["::"+klass.constant_path.slice] << [path,klass] if klass.body
    end
  end
  plans=[]
  held=[]
  wanted.each do |key|
    owner,single,name=key
    next if single || !classes[owner].one?
    path,klass=classes[owner].first
    declarations=klass.body.body.grep(Prism::CallNode).select do |n|
      !n.receiver && n.name==:attr_reader && n.arguments&.arguments&.any? { Prism::SymbolNode===_1 && _1.unescaped==name }
    end
    next unless declarations.one?
    ivar="@#{name}"
    stores=[]
    uses=[]
    args=[]
    blocked=[]
    klass.body.body.grep(Prism::DefNode).each do |fn|
      next if fn.receiver
      fn.breadth_first_search do |n|
        if n.respond_to?(:name) && n.name.to_s==ivar && !n.is_a?(Prism::InstanceVariableReadNode)
          if Prism::InstanceVariableWriteNode===n
            params={}
            if Prism::LocalVariableReadNode===n.value && fn.parameters&.compact_child_nodes&.size==1 &&
                fn.parameters.requireds.first&.name==n.value.name && Prism::StatementsNode===fn.body && fn.body.body.first.equal?(n)
              target="#{owner}##{fn.name}"
              edges=ReaderExits.literal_edges(target,calls,evidence["rows"])
              if edges && !indirect.include?(fn.name.to_s) && ENV["CLOSED_LITERAL"]=="1" && ENV["REVOKE"]!=target
                params[n.value.name]="::String"
                args << {key:[owner,false,fn.name.to_s],param:n.value.name.to_s,edges:}
              end
            end
            stores << [fn.name,n.location.start_offset,ReaderExits.exits(n.value,uses,params)]
          else
            blocked << "compound"
          end
        end
        false
      end
    end
    relevant=[]
    klass.breadth_first_search do |n|
      relevant << n.location.start_offset if n.respond_to?(:name) && n.name.to_s==ivar && !n.is_a?(Prism::InstanceVariableReadNode)
      blocked << "reflection" if Prism::CallNode===n && %i[instance_variable_set remove_instance_variable].include?(n.name)
      false
    end
    blocked << "uncovered" unless relevant.sort==stores.map { _1[1] }.sort
    values=stores.flat_map(&:last).uniq
    blocked << "unknown" if values.include?(nil) || (values-["nil"]).size!=1
    blocked << "revoked" if uses.any? { _1.last.to_s==ENV["REVOKE"] }
    unless blocked.empty?
      held << [key,blocked]
      next
    end
    # Always include the uninitialized state unless the construction path is separately assumed.
    init=klass.body.body.grep(Prism::DefNode).select { !_1.receiver && _1.name==:initialize }
    assigned=init.one? && Prism::StatementsNode===init.first.body &&
      init.first.body.body.any? { Prism::InstanceVariableWriteNode===_1 && _1.name.to_s==ivar }
    guaranteed=ENV["NORMAL_INIT"]=="1" && assigned && !values.include?("nil") &&
      !init.first.breadth_first_search { |n| Prism::ReturnNode===n || Prism::RescueNode===n }
    type=(values-["nil"]).first+(guaranteed ? "" : "?")
    plans << {key:,type:,path:,sha:sources.fetch(path),macro:declarations.first.location.start_offset,stores:,uses:,args:,guaranteed:}
  end
  FileUtils.cp_r(prior,out)
  edits=plans.map { |r| [r[:key],nil,r[:type]] }+plans.flat_map { |r| r[:args].map { [_1[:key],_1[:param],"::String"] } }
  require_relative "slot_patch"
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({boot:data["boot"],plans:,held:,verified:false,source_set:Digest::SHA256.file("#{run}/sources.json").hexdigest,index:Digest::SHA256.file(index).hexdigest,
    assumptions:["standard attr_reader and conversion returns; no external/reopened/descendant writes, dynamic self or reflection",
      "literal propagation requires all callers in index, no other entry or alias",
      "NORMAL_INIT requires successful construction before reads, no allocate/deserialization or early escape",
      "rebuild on change to any constructor, write, receiver lookup, conversion, entry or source set"]}))
  p edits
end
