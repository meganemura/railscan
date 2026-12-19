require_relative "view_exit"

module TemplateArgs
  extend self
  def contract(x,tree,routes)
    case x
    when Prism::StringNode,Prism::InterpolatedStringNode then return "literal"
    when Prism::CallNode
      return if x.receiver || x.block
      return "raw" if x.name==:raw
      return "route:"+x.name.to_s if routes.include?(x.name.to_s)
    when Prism::LocalVariableReadNode
      blocks=AssociationGuard.nodes(tree,Prism::CallNode).select do |c|
        b=c.block
        next unless c.name==:each && Prism::BlockNode===b && Prism::ArrayNode===c.receiver &&
          !c.arguments && c.receiver.elements.all? { Prism::StringNode===_1 }
        params=b.parameters&.parameters
        next unless params && params.compact_child_nodes.size==1 && params.requireds.first&.name==x.name
        b.body && b.body.breadth_first_search { _1.equal?(x) } &&
          !b.body.breadth_first_search { |n| n.respond_to?(:name) && n.name==x.name && !(Prism::LocalVariableReadNode===n) }
      end
      return "literal array each" if blocks.size==1
    end
    nil
  end

  def collect(root,facts,keys,manifest)
    templates=facts.fetch("templates")
    ns=facts["namespaces"].to_h { [_1["name"],_1] }
    hosts=facts["views"].to_h { [_1["owner"],_1["helpers"]] }
    rows=Hash.new { |h,k| h[k]=[] }
    names=keys.map(&:last)
    sources=templates.map { |t| [t["path"],"def template\n"+t.fetch("code")+"\nend",t["owners"]] }
    files=(facts.dig("inputs","files").keys.grep(/\.rb$/)+Dir.glob("spec/**/*.rb",base:root)).uniq
    files.each do |path|
      manifest[path]=File.file?("#{root}/#{path}") ? Digest::SHA256.file("#{root}/#{path}").hexdigest : nil
      next if path=="config/sigfactory.rb" && !File.exist?("#{root}/#{path}")
      src=File.read("#{root}/#{path}")
      sources << [path,src,nil] if names.any? { src.include?(_1) }
    end
    sources.each do |path,src,owners|
      sha=Digest::SHA256.file("#{root}/#{path}").hexdigest
      expected=facts.dig("inputs","files",path)
      raise path if expected && expected!=sha
      parsed=Prism.parse(src)
      raise path unless parsed.success?
      tree=parsed.value
      AssociationGuard.nodes(tree,Prism::CallNode).each do |n|
        next unless names.include?(n.name.to_s)
        args=n.arguments&.arguments || []
        keys.select { _1.last==n.name.to_s }.each do |key|
          mod=key.first.delete_prefix("::")
          routes=owners&.map { |owner| [owner,hosts.fetch(owner,[]).flat_map { ViewExit.paths(ns,_1,mod) }] }
          kind=if routes && !n.receiver && !routes.empty? && routes.all? { !_1.last.empty? }
            "view"
          elsif path.start_with?("spec/helpers/") && n.receiver&.slice=="helper"
            "spec helper"
          else
            "unknown"
          end
          labels=args.map { contract(_1,tree,facts["route_helpers"]) }
          labels=[] if kind=="unknown" || args.any? { Prism::SplatNode===_1 || Prism::ForwardingArgumentsNode===_1 }
          rows[key] << {path:,sha:,span:AssociationGuard.span(n),compiled:!!owners,kind:,routes:,labels:}
        end
      end
    end
    rows
  end
end

if __FILE__==$PROGRAM_NAME
  root,prior,methods,views,boot,out=ARGV
  raise if File.exist?(out)
  data=JSON.parse(File.read(methods))
  view=JSON.parse(File.read(views))
  raise unless data["boot"]==view["boot"] && data["boot"]==Digest::SHA256.file(boot).hexdigest
  facts=JSON.parse(File.read(boot))
  table=data["methods"].to_h { [_1["key"],_1] }
  keys=view["plans"].select { _1["active"] }.map { _1["key"] }
  manifest={}
  rows=TemplateArgs.collect(root,facts,keys,manifest)
  plans=[]
  keys.each do |key|
    refs=rows[key]
    next unless refs.any? { _1[:kind]=="view" }
    method=facts["namespaces"].find { _1["name"]==key.first.delete_prefix("::") }["defined_methods"].find { !_1["singleton"] && _1["name"]==key.last }
    method["parameters"].take_while { _1.first=="req" }.each_with_index do |(_,param),i|
      next unless table[key]["params"][param]==false
      ids=refs.map { _1[:labels][i] }.uniq
      next if ids.include?(nil)
      ids+=refs.map { "source:"+_1[:path] }.uniq+["lookup:"+key.join("/")]
      plans << {key:,param:,i:,ids:,active:ENV["CLOSED_VIEWS"]=="1" && !ids.include?(ENV["REVOKE"])}
    end
  end
  edits=plans.select { _1[:active] }.map { [_1[:key],_1[:param],"::String"] }
  FileUtils.cp_r(prior,out)
  SlotPatch.apply(prior,out,data,table,edits)
  File.write(out+"-methods.json",JSON.generate(data))
  File.write(out+".json",JSON.pretty_generate({verified:false,rename:false,boot:data["boot"],plans:,rows:rows.to_a,
    manifest:,invalidate:["template boot or compiled body changed","added or removed Ruby or template entry","owner lookup or argument contract changed"],
    templates:facts["templates"].size,methods:Digest::SHA256.file(methods).hexdigest,
    assumes:["all callers in saved template bodies, indexed Ruby and spec sources; no missing config entry, reflection, indirect aliases or external sends",
      "helper and route lookup stable for all hosts, standard raw, routes return String, standard literal Array each; template span relative to wrapped code"]}))
  p edits
end
