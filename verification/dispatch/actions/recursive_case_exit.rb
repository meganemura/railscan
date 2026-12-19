require_relative "cache_store_paths"
module RecursiveCaseExit
  extend self
  def only_nil_returns(fn)
    AssociationGuard.nodes(fn,Prism::ReturnNode).all? do |ret|
      !ret.arguments || (ret.arguments.arguments.size==1 && Prism::NilNode===ret.arguments.arguments.first)
    end
  end

  def seed(fn)
    return unless !fn.receiver && Prism::StatementsNode===fn.body && only_nil_returns(fn)
    c=fn.body.body.last
    return unless Prism::CaseNode===c && !c.else_clause && Prism::LocalVariableReadNode===c.predicate
    return unless c.conditions.size==2 && c.conditions.all? { |w| Prism::WhenNode===w && w.conditions.size==1 && w.statements }
    direct,recursive=c.conditions
    return unless direct.statements.body.size==1 && Prism::LocalVariableReadNode===direct.statements.body.first &&
      direct.statements.body.first.name==c.predicate.name
    klass=direct.conditions.first
    return unless Prism::ConstantPathNode===klass && klass.slice.match?(/\A[A-Z]\w*(::[A-Z]\w*)+\z/)
    step=recursive.statements.body.last
    return unless AssociationGuard.call(step,fn.name) && !step.receiver
    [klass.slice,step,c]
  end

  def wrapper(fn)
    return unless only_nil_returns(fn)
    body=fn.body
    if Prism::BeginNode===body
      rescue_path=body.rescue_clause
      return unless rescue_path && !rescue_path.subsequent && !body.ensure_clause && !body.else_clause &&
        rescue_path.statements&.body&.size==1 && Prism::NilNode===rescue_path.statements.body.first
      body=body.statements
    end
    return unless Prism::StatementsNode===body
    t=body.body.last
    t if Prism::CallNode===t && !t.block && !t.safe_navigation?
  end

  def run(root,ledger,table)
    defs={}
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless rows.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise path unless tree.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      tree.value.statements.body.grep(Prism::ClassNode).each do |cl|
        next unless cl.body && Prism::ConstantReadNode===cl.constant_path
        cl.body.body.grep(Prism::DefNode).each do |fn|
          next if fn.receiver
          key=["::"+cl.constant_path.slice,false,fn.name.to_s]
          next unless table[key] && !table[key]["result"]
          defs[key]=defs.key?(key) ? nil : [fn,index]
        end
      end
    end
    plans={}
    defs.compact!
    defs.each do |key,(fn,index)|
      klass,step,c=seed(fn)
      next unless klass
      edge=CachePaths.direct(index,step,key.first+"#"+key.last)
      next unless edge
      plans[key]={key:,type:"::#{klass}?",edge:,case_span:AssociationGuard.span(c),
        nil_returns:AssociationGuard.nodes(fn,Prism::ReturnNode).map { AssociationGuard.span(_1) },
        ids:["case:"+klass,"recursion:"+key.join("/"),key.join("/")]}
    end
    loop do
      old=plans.size
      defs.each do |key,(fn,index)|
        next if plans.key?(key)
        t=wrapper(fn)
        next unless t
        row=CachePaths.lookup(index,t)
        next unless row
        dependencies=[]
        parents=plans.keys.select { |p| p.last==t.name.to_s && row["candidates"]==[p.first+"#"+p.last] && row["hold"].empty? }
        if parents.empty? && !t.receiver && Prism::BeginNode===fn.body && row["candidates"].empty? &&
            row["receiver"]==key.first && row["context"]==key.first && t.arguments&.arguments&.any? { Prism::SplatNode===_1 }
          parents=plans.keys.select { |p| p.first==key.first && p.last==t.name.to_s }
          dependencies << "splat-self"
        end
        next unless parents.size==1
        parent=plans.fetch(parents.first)
        plans[key]={key:,type:parent[:type],edge:row,parent:parents.first,ids:parent[:ids]+dependencies+[key.join("/")]}
      end
      break if plans.size==old
    end
    plans.values
  end
end
if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=RecursiveCaseExit.run(root,ledger,table)
  edits=[]
  plans.each do |p|
    next if p[:ids].include?("splat-self") && ENV["SPLAT_SELF"]!="1"
    next if p[:ids].include?(ENV["REVOKE"])
    next if ENV.fetch("HOLD_DECL","").split(",").include?(p[:key].join("/"))
    edits << [p[:key],p[:param],p[:type]]
  end
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,edits:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["ordinary Class#=== and stable constant resolution, no hidden local mutation or control bypass",
      "induction only over finite returns, recursive self-dispatch stable including subclasses",
      "SPLAT_SELF assumes untyped positional forwarding resolves to the same instance definition or raises"]}))
  p edits
end
