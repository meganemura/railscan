# frozen_string_literal: true
require_relative "aligned_exit"

module KeywordSources
  module_function
  def scalar(n)
    case n
    when Prism::NilNode then "nil"
    when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
    when Prism::CallNode
      "::String" if n.name==:to_json && !n.arguments && !n.block && !n.safe_navigation? &&
        [Prism::ArrayNode,Prism::HashNode].include?(n.receiver.class)
    end
  end

  def sources(call,parents,keys)
    return if call.receiver || call.block || !call.arguments
    args = call.arguments.arguments
    return if args.any? { Prism::SplatNode === _1 || Prism::ForwardingArgumentsNode === _1 }
    kw = args.grep(Prism::KeywordHashNode)
    return [] if kw.empty?
    fields = []
    kw.first.elements.each do |pair|
      if Prism::AssocSplatNode === pair
        var = pair.value
        return unless Prism::LocalVariableReadNode === var
        loop_node = parents.reverse.find { Prism::CallNode === _1 && _1.block }
        return unless loop_node && loop_node.name==:each && Prism::ArrayNode === loop_node.receiver &&
          loop_node.block.parameters&.slice=="|#{var.name}|" && loop_node.block.body.body.first.equal?(call)
        loop_node.receiver.elements.each do |item|
          return unless Prism::HashNode === item
          fields.concat(item.elements)
        end
      else
        fields << pair
      end
    end
    fields.filter_map do |pair|
      return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
      key = pair.key.unescaped
      next unless keys.include?(key)
      t = scalar(pair.value) or return
      [key,t,pair.location.start_offset]
    end
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,path,file,method,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  src = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(src)==data["sources"][path]
  top = Prism.parse(src).value.statements.body.first
  fn = top.body.body.grep(Prism::DefNode).find { _1.name.to_s==method } or raise
  defaults = fn.parameters.keywords.to_h { |kw| [kw.name.to_s,KeywordSources.scalar(kw.value)] }
  raise if defaults.empty? || defaults.value?(nil)
  sites = []
  sources = {}
  Dir.glob("{app,test,config,db,lib}/**/*.rb",base:app).sort.each do |p|
    code = File.read(File.join(app,p))
    next unless code.include?(method)
    sources[p] = Digest::SHA256.hexdigest(code)
    tree = Prism.parse(code)
    raise unless tree.success?
    visit = lambda do |n,parents|
      if Prism::CallNode === n && n.name.to_s==method
        values = KeywordSources.sources(n,parents,defaults.keys) or raise "#{p} at #{n.location.start_line}"
        sites << [p,n.location.start_offset,values]
      elsif Prism::SymbolNode === n && n.unescaped==method
        raise p
      end
      n.compact_child_nodes.each { visit.call(_1,parents+[n]) }
    end
    visit.call(tree.value,[])
  end
  raise if sites.empty?
  sig = File.read(File.join(root,file+".rbs"))
  key = [top.constant_path.slice,"instance",method]
  raise unless sig.lines[1].split[1]=="::"+key.first && !data["evidence"].any? { _1["key"]==key }
  before = sig.lines.map(&:chomp).grep(/^  def #{Regexp.escape(method)}: /).fetch(0)
  after = before
  inferred = {}
  defaults.each do |name,t|
    domain = ([t]+sites.flat_map { |_,_,v| v.select { _1.first==name }.map { _1[1] } }).uniq.sort
    next unless domain.include?("::String")
    inferred[name] = "::String"+(domain.include?("nil") ? "?" : "")
    after = after.sub("?#{name}: untyped","?#{name}: #{inferred[name]}")
  end
  if ENV["TUPLE"]=="1"
    raise unless Prism::StatementsNode === fn.body && fn.body.body.one?
    raise if fn.breadth_first_search { |n| %i[return_node local_variable_write_node block_node].include?(n.type) }
    expr = fn.body.body.last
    raise unless Prism::CallNode === expr && expr.name==:[]= && expr.attribute_write?
    arr = expr.arguments.arguments.last
    raise unless Prism::ArrayNode === arr && arr.elements.size==2
    x,y = arr.elements
    raise unless inferred[x.slice]=="::String" && Prism::OrNode === y && inferred[y.left.slice]=="::String?" &&
      KeywordSources.scalar(y.right)=="::String"
    after = after.sub(/ -> untyped$/," -> [::String, ::String]")
  end
  raise if before==after
  puts [sites.size,after].inspect
  sig = sig.sub(before) { after }
  RBS::Parser.parse_signature(sig)
  data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
    "origin"=>{defaults:,sources:,sites:,inferred:,assumes:"Closed Ruby calls, standard Array#each, to_json String on normal exit, no alias, hidden entry or mutation of literal rows. Assignment returns RHS. Revoke on source, signature, dispatch or API changes."}}
  FileUtils.mkdir_p(out)
  File.write(File.join(out,file+".rbs"),sig)
  File.write(out+".json",JSON.generate(data))
end
