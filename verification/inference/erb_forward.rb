# frozen_string_literal: true
require_relative "erb_keywords"
require_relative "literal_container"

module ErbForward
  module_function
  def site(line)
    parsed = ErbKeywords.read(line)
    return parsed if parsed
    m = /\A<%=\s*([^%]+)\s*%>\z/.match(line.strip) or return
    t = Prism.parse(m[1])
    return unless t.success? && t.value.statements.body.one?
    n = t.value.statements.body.first
    return unless Prism::CallNode === n && n.arguments && !n.block &&
      n.arguments.arguments.all? { Prism::LocalVariableReadNode === _1 || Prism::CallNode === _1 }
    [n.name,n.receiver&.slice,{}]
  end

  def defaults(fn)
    (fn.parameters&.keywords || []).filter_map do |kw|
      next unless Prism::OptionalKeywordParameterNode === kw && LiteralContainer.infer(kw.value)=="bool"
      [kw.name.to_s,"bool"]
    end.to_h
  end

  def forwarded(fn,call,types)
    return if call.receiver || call.block || !call.arguments
    args = call.arguments.arguments
    return unless Prism::StringNode === args.first && args.size.between?(1,2)
    return {} if args.one?
    kw = args.last
    return unless Prism::KeywordHashNode === kw
    pairs = kw.elements.map do |entry|
      return unless Prism::AssocNode === entry && Prism::SymbolNode === entry.key &&
        Prism::LocalVariableReadNode === entry.value && entry.value.depth==0
      v = entry.value.name
      return unless types[v.to_s]=="bool"
      return if fn.body.breadth_first_search { |x| x.respond_to?(:name) && x.name==v &&
        x.type.to_s.start_with?("local_variable") && !x.is_a?(Prism::LocalVariableReadNode) }
      [entry.key.unescaped,"bool"]
    end
    pairs.to_h
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,file,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  path = "app/helpers/#{file}.rb"
  src = File.read(File.join(app,path))
  raise unless Digest::SHA256.hexdigest(src)==data["sources"][path]
  top = Prism.parse(src).value.statements.body.first
  owner = top.constant_path.slice
  defs = top.body.body.grep(Prism::DefNode).reject(&:receiver)
  names = defs.map(&:name)
  raise unless names.uniq.size==names.size
  sites = Hash.new { |h,k| h[k]=[] }
  counts = Hash.new(0)
  sources = {}
  Dir.glob("{app,test,lib,config,db}/**/*.{rb,erb,haml,slim,builder,jbuilder}",base:app).sort.each do |p|
    s = File.read(File.join(app,p))
    next unless names.any? { s.include?(_1.to_s) }
    sources[p] = Digest::SHA256.hexdigest(s)
    names.each { |n| counts[n]+=s.scan(/(?<!\w)#{Regexp.escape(n)}(?!\w)/).size }
    next unless p.end_with?(".erb")
    s.each_line.with_index(1) do |line,i|
      n,receiver,kw = ErbForward.site(line)
      sites[n] << [p,i,kw] if names.include?(n) && !receiver
    end
  end
  inferred = {}
  defs.each do |fn|
    calls = sites[fn.name]
    next unless calls.any? && counts[fn.name]==calls.size+1
    types = ErbForward.defaults(fn).select { |k,t| calls.all? { _1.last.fetch(k,t)==t } }
    inferred[fn.name] = types unless types.empty?
  end
  defs.each do |fn|
    next unless sites[fn.name].empty? && fn.parameters&.requireds&.one?
    inputs = defs.flat_map do |parent|
      FormFlow.nodes(parent.body).grep(Prism::CallNode).filter_map do |call|
        next unless call.name==fn.name
        types = ErbForward.forwarded(parent,call,inferred.fetch(parent.name,{})) or next
        [parent.name,call.location.start_offset,types]
      end
    end
    next if inputs.empty? || counts[fn.name]!=inputs.size+1
    types = ErbForward.defaults(fn).select { |k,t| inputs.all? { _1.last.fetch(k,t)==t } }
    next if types.empty?
    sites[fn.name] = inputs
    inferred[fn.name] = types.merge("$first"=>"::String")
  end
  sig = File.read(File.join(root,file+".rbs"))
  defs.each do |fn|
    types = inferred[fn.name] or next
    key = [owner,"instance",fn.name.to_s]
    before = sig.lines.map(&:chomp).grep(/^  (private )?def #{Regexp.escape(fn.name)}: /).fetch(0)
    after = before.dup
    types.each do |k,t|
      if k=="$first"
        after.sub!("(untyped ","(::String ")
      else
        after.sub!("?#{k}: untyped","?#{k}: #{t}")
      end
    end
    n = fn.body.body.first if Prism::StatementsNode === fn.body && fn.body.body.one?
    if Prism::IfNode === n && !n.subsequent && n.statements.body.one? &&
        LiteralContainer.infer(n.statements.body.first)=="::Hash[::Symbol, ::String]" &&
        !fn.body.breadth_first_search { Prism::ReturnNode === _1 }
      after = after.sub(/ -> untyped$/," -> ::Hash[::Symbol, ::String]?")
    end
    next if before==after
    prior = data["evidence"].select { _1["key"]==key }
    raise unless prior.empty? || (prior.one? && before.end_with?(prior.first.fetch("after")))
    data["evidence"].delete(prior.first) unless prior.empty?
    puts after
    sig = sig.sub(before) { after }
    data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
      "origin"=>{prior:,sources:,sites:,counts:,inferred:,assumes:"Closed templates, unique helper dispatch, literal keys, standard interpolation, omitted keyword defaults. Revoke on source set, dynamic helper entry, mutation or dispatch changes."}}
  end
  RBS::Parser.parse_signature(sig)
  FileUtils.mkdir_p(out)
  File.write(File.join(out,file+".rbs"),sig)
  File.write(out+".json",JSON.generate(data))
end
