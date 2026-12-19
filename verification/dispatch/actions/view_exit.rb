require_relative "association_guard"

module ViewExit
  extend self
  API={content_tag:"TagHelper",image_tag:"AssetTagHelper",raw:"OutputSafetyHelper",
    link_to:"UrlHelper",capture:"CaptureHelper",number_to_human:"NumberHelper"}.freeze

  def paths(ns,name,target,seen=[])
    return [] if seen.include?(name)
    chain=seen+[name]
    return [chain] if name==target
    return [] unless ns[name]
    %w[prepends includes].flat_map do |kind|
      ns[name].fetch(kind,[]).flat_map { |child| paths(ns,child,target,chain) }
    end
  end

  def exits(n)
    case n
    when Prism::StatementsNode then exits(n.body.last)
    when Prism::IfNode,Prism::UnlessNode
      other=Prism::IfNode===n ? n.subsequent : n.else_clause
      exits(n.statements)+exits(other)
    when Prism::ElseNode then exits(n.statements)
    when Prism::StringNode then [:string]
    when Prism::NilNode,nil then [:nil]
    when Prism::CallNode
      return [:unknown] if n.receiver || !API.key?(n.name)
      return [:unknown] if n.name==:capture && !(Prism::BlockNode===n.block)
      return [:unknown] if n.name==:number_to_human && !n.arguments
      %i[capture number_to_human].include?(n.name) ? [n,:nil] : [n]
    else [:unknown]
    end
  end

  def resolve(call,rows,owner)
    loc=call.location
    stop=call.block ? (call.closing_loc || call.arguments&.location || call.message_loc) : loc
    key=[loc.start_line,loc.start_column,stop.end_line,stop.end_column,call.name.to_s]
    matches=rows[key]
    return unless matches&.size==1
    row=matches.first
    api="::ActionView::Helpers::#{API.fetch(call.name)}##{call.name}"
    allowed=[api,"::#{owner}::_View##{call.name}"]
    return unless (row["candidates"]-allowed).empty?
    return unless row["hold"].empty? || (row["candidates"].empty? && row["hold"]==["non-unique or untyped"])
    {api:,row:}
  end

  def analyze(root,facts,ledger,table)
    ns=facts["namespaces"].to_h { [_1["name"],_1] }
    raise unless ns.size==facts["namespaces"].size
    plans=[]
    ledger["rows"].group_by { _1["site"].first }.each do |path,rows|
      next unless path.start_with?("app/helpers/")
      src=File.read("#{root}/#{path}")
      sha=Digest::SHA256.hexdigest(src)
      raise path unless facts.dig("inputs","files",path)==sha && rows.all? { _1["site"][1]==sha }
      tree=Prism.parse(src)
      raise path unless tree.success?
      index=rows.group_by { |r| _,_,a,b,name=r["site"]; [a["line"],a["column"],b["line"],b["column"],name] }
      tree.value.statements.body.grep(Prism::ModuleNode).each do |mod|
        owner=mod.constant_path.slice
        next unless ns[owner] && mod.body
        views=facts["views"].filter_map do |v|
          routes=v["helpers"].flat_map { |from| paths(ns,from,owner) }
          [v["owner"],routes] unless routes.empty?
        end
        next if views.empty?
        hosts=ns.values.select { |h| h["kind"]=="class" && !paths(ns,h["name"],owner).empty? }.map { _1["name"] }
        mixed=ns[owner]["self_type"]!="ActionView::Base" || !hosts.empty?
        mod.body.body.grep(Prism::DefNode).each do |fn|
          key=["::"+owner,false,fn.name.to_s]
          next if fn.receiver || !table[key] || table[key]["result"] || !fn.body
          next unless ns[owner]["defined_methods"].count { !_1["singleton"] && _1["name"]==key.last }==1
          next if fn.breadth_first_search { |x| Prism::ReturnNode===x || Prism::BreakNode===x }
          values=exits(fn.body)
          next if values.include?(:unknown)
          sends=values.grep(Prism::CallNode)
          next if sends.empty?
          edges=sends.map { resolve(_1,index,owner) }
          next if edges.include?(nil)
          names=sends.map { _1.name.to_s }
          conflicts=ns.values.select { |h| h["defined_methods"].any? { |m| !m["singleton"] && names.include?(m["name"]) } }
          next unless conflicts.empty?
          next if facts["views"].any? { |v| v["helper_methods"].any? { names.include?(_1["name"]) } }
          ids=edges.map { _1[:api] }+["module:"+owner,"source:"+path]+views.map { "view:"+_1.first }
          ids << "body:"+owner+"#"+key.last
          ids << "mixed-host" if mixed
          type=values.include?(:nil) ? "::String?" : "::String"
          plans << {key:,path:,sha:,edges:,views:,hosts:,mixed:,type:,ids:,
            active:(!mixed || ENV["MIXED_HOST"]=="1") && (ids & ENV.fetch("REVOKE","").split(",")).empty?}
        end
      end
    end
    plans
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,index,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  ledger=JSON.parse(File.read(index))
  raise unless data["boot"]==ledger["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  table=data["methods"].to_h { [_1["key"],_1] }
  plans=ViewExit.analyze(root,JSON.parse(File.read(boot)),ledger,table)
  edits=plans.select { _1[:active] }.map { [_1[:key],nil,_1[:type]] }
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,
    index:Digest::SHA256.file(index).hexdigest,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["views and module paths are inclusion witnesses only, no linearization or coverage claim",
      "all successful sends use the listed Rails contracts, no shadowing by host, singleton, missing fallback or reload",
      "MIXED_HOST includes non-view hosts only if send raises or same normal contract; ordinary capture returns string or nil",
      "standard Rails rendering and no injected nonlocal exits"]}))
  p edits
end
