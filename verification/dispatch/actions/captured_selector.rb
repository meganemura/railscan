require "prism"
require "json"
require "digest"
module CapturedSelector
  def self.key(node)
    loc=node.location
    [node.name.to_s,loc.start_line,loc.start_column,loc.end_line,loc.end_column]
  end

  def self.bindings(defn,call)
    return unless !call.receiver && !call.block && call.arguments && call.name==defn.name
    params=defn.parameters
    return unless params && !params.rest && !params.keyword_rest && !params.block &&
      params.optionals.empty? && params.posts.empty? &&
      params.requireds.all?{|n|Prism::RequiredParameterNode===n} &&
      params.keywords.all?{|n|Prism::RequiredKeywordParameterNode===n}
    args=call.arguments.arguments.dup
    labels=Prism::KeywordHashNode===args.last ? args.pop.elements : []
    return unless args.size==params.requireds.size && args.all?{|n|Prism::SymbolNode===n}
    pairs=labels.map do |item|
      return unless Prism::AssocNode===item && Prism::SymbolNode===item.key && Prism::SymbolNode===item.value
      [item.key.unescaped.to_sym,item.value.unescaped]
    end
    return unless pairs.map(&:first).sort==params.keywords.map(&:name).sort
    params.requireds.map(&:name).zip(args.map(&:unescaped)).to_h.merge(pairs.to_h)
  end

  def self.sites(defn,bindings)
    return {} unless bindings && Prism::StatementsNode===defn.body
    result={}
    defn.body.body.each do |stmt|
      return {} unless Prism::CallNode===stmt && !stmt.receiver
      next if stmt.name==:private && !stmt.block && stmt.arguments&.arguments&.all?{|n|Prism::SymbolNode===n}
      return {} unless stmt.name==:define_method && stmt.arguments&.arguments&.one? &&
        Prism::SymbolNode===stmt.arguments.arguments.first && Prism::BlockNode===stmt.block && !stmt.block.parameters
      block=stmt.block
      return {} unless Prism::StatementsNode===block.body && block.body.body.one?
      node=block.body.body.first
      while Prism::CallNode===node
        return {} if node.block || node.safe_navigation?
        if node.name==:send
          return {} unless node.arguments&.arguments&.one?
          arg=node.arguments.arguments.first
          return {} unless Prism::LocalVariableReadNode===arg && arg.depth==1 && bindings.key?(arg.name)
          result[key(node)]=[stmt.arguments.arguments.first.unescaped,arg.name,bindings[arg.name]]
        elsif node.arguments
          return {} unless node.arguments.arguments.all?{|a|Prism::SelfNode===a}
        end
        node=node.receiver
      end
      return {} if node
    end
    result
  end
end

if $PROGRAM_NAME==__FILE__
  root,input,out=ARGV
  doc=JSON.parse(File.read(input))
  sources={}
  files=doc["files"].select{|f|f["kind"]=="ruby"}
  raise unless files.all?{|f|f["status"]=="typed" && f["unchecked"]==[]}
  name=:positioned_within
  target="::Positionable::ClassMethods#positioned_within"
  defs=[]
  entries=[]
  files.each do |f|
    path=f["path"]
    source=File.read(File.join(root,path))
    sources[path]=Digest::SHA256.hexdigest(source)
    ast=Prism.parse(source)
    raise unless ast.success?
    ast.value.breadth_first_search do |n|
      defs<<[f,n] if Prism::DefNode===n && n.name==name
      if Prism::CallNode===n && n.name==name
        loc=n.location
        rows=f["calls"].select{|c|c["start"].values_at("line","column")==[loc.start_line,loc.start_column] && c["method_name"]==name.to_s}
        raise unless rows.one? && rows.first["method_decls"]==[target] && rows.first["kind"]=="typed"
        entries<<[path,n]
      end
      false
    end
  end
  raise unless defs.one? && entries.one?
  file,defn=defs.first
  path,call=entries.first
  bindings=CapturedSelector.bindings(defn,call)
  sites=CapturedSelector.sites(defn,bindings)
  raise unless sites.size==3
  deps=%w[all_macro_entries same_definition stable_capture standard_send no_proxy_forwarding]
  lost=deps & ENV["HOLD"].to_s.split(",")
  replaced=[]
  file["calls"].each do |c|
    key=[c["method_name"],*%w[start end].flat_map{|k|c[k].values_at("line","column")}]
    next unless sites.key?(key)
    next if c["receiver"].nil?
    raise unless c["arguments"].map{|a|a["node"]}==["lvar"] && c["keywords"]=={} && c["keyword_splats"]==[]
    replaced<<key
    c["arguments"]=[{"node"=>"sym","type"=>"::Symbol"}] if lost.empty?
  end
  raise unless replaced.size==2
  File.write(out,JSON.generate(doc))
  File.write(out+".proof",JSON.generate({sources:,input:Digest::SHA256.file(input).hexdigest,target:,path:,bindings:,sites:sites.to_a,replaced:,deps:,lost:,verified:false,rename:false}))
  p sites
end
