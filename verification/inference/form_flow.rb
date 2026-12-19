# frozen_string_literal: true
require_relative "request_forward"

module FormFlow
  module_function
  BUILDER = "ActionView::Helpers::FormBuilder"
  def nodes(tree)
    all = [tree]
    all.each { all.concat(_1.compact_child_nodes) }
    all
  end

  def definitions(stmts,scope="",&block)
    return unless Prism::StatementsNode === stmts
    stmts.body.each do |node|
      if Prism::ModuleNode === node || Prism::ClassNode === node
        name = node.constant_path.slice
        next if !scope.empty? && name.include?("::")
        definitions(node.body,[scope,name].reject(&:empty?).join("::"),&block)
      elsif Prism::DefNode === node && !node.receiver
        yield scope,node
      end
    end
  end

  def literal(src)
    tree = Prism.parse(src.gsub(/<%[=-]?/,"   ").gsub(/-?%>/,";"))
    return unless tree.success?
    outer, = tree.value.statements.body
    return unless tree.value.statements.body.size==1 && Prism::CallNode === outer && !outer.receiver
    block = outer.block
    return unless Prism::BlockNode === block && block.parameters&.parameters&.requireds&.size==1
    arg = block.parameters.parameters.requireds.first
    return unless Prism::RequiredParameterNode === arg && block.body&.body&.size==1
    send = block.body.body.first
    return unless Prism::CallNode === send && Prism::LocalVariableReadNode === send.receiver && send.receiver.name==arg.name
    val = send.arguments&.arguments&.first
    return unless Prism::SymbolNode === val
    [outer.name,send.name,val.unescaped]
  end

  def transfer(fn,idx,receiver)
    param = fn.parameters&.requireds&.at(idx)
    return unless Prism::RequiredParameterNode === param
    uses = nodes(fn.body).select { _1.respond_to?(:name) && _1.name==param.name }
    return unless uses.all? { Prism::LocalVariableReadNode === _1 && _1.depth==0 }
    hits = nodes(fn.body).grep(Prism::CallNode).filter_map do |send|
      next unless send.receiver&.slice==receiver && send.arguments
      args = send.arguments.arguments
      next if args.any? { Prism::SplatNode === _1 }
      i = args.index { uses.include?(_1) }
      [send.name,i,send.location.start_offset] if i
    end
    hits.first if hits.size==1
  end

  def derive(texts)
    defs = Hash.new { |h,k| h[k]=[] }
    inputs = Hash.new { |h,k| h[k]=[] }
    texts.each do |path,src|
      next unless path.end_with?(".rb")
      parsed = Prism.parse(src)
      raise path unless parsed.success?
      definitions(parsed.value.statements) { |owner,fn| defs[fn.name] << [owner,fn,path] }
      next unless path.start_with?("app/controllers/")
      nodes(parsed.value).grep(Prism::CallNode).each do |n|
        input = RequestForward.direct(n)
        inputs[n.name] << input.merge(path:) if input
      end
    end
    count = ->(n) { texts.values.sum { _1.scan(/(?<!\w)#{Regexp.escape(n)}(?!\w)/).size } }
    texts.filter_map do |path,src|
      next unless path.end_with?(".erb") && src.include?("<%=")
      wrapper,name,sym = literal(src)
      next unless name && defs[wrapper].size==1
      wrapper_fn = defs[wrapper].first[1]
      body = wrapper_fn.body
      next unless Prism::StatementsNode === body && body.body.size==1
      form = body.body.first
      next unless Prism::CallNode === form && form.name==:form_with && !form.receiver && Prism::BlockArgumentNode === form.block
      next unless defs[name].size==2 && count.call(name)==4
      builder,helper = defs[name].partition { _1.first==BUILDER }
      next unless builder.size==1 && helper.size==1
      dst,position,site = transfer(builder.first[1],0,"@template")
      next unless dst==name && position==1
      recv = helper.first[1].parameters.requireds.first.name.to_s
      target,idx,send_site = transfer(helper.first[1],position,recv)
      next unless target && idx==0 && defs[target].size==1 && inputs[target].size==1 && count.call(target)==3
      proof = {path:,wrapper:,sym:,site:,send_site:,input:inputs[target].first}
      [[builder.first,0,"::Symbol"],[helper.first,position,"::Symbol"],[defs[target].first,0,"(::Symbol | ::request_value)"]].map do |(owner,fn,file),i,type|
        {key:[owner,"instance",fn.name.to_s],param:fn.parameters.requireds.fetch(i).name,type:,file:,proof:}
      end
    end
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  dir = File.join(root,"sig/sigfactory")
  raise unless File.read(File.join(dir,"request_value.rbs"))==RequestForward::API
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  FormFlow.derive(texts).each do |chain|
    edges = []
    chain.each do |row|
      next if row[:type].include?("request_value") && ENV["PROBE_JOIN"]!="1"
      key = row[:key]
      rel = key.first.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
      sig = File.read(File.join(dir,rel))
      raise unless sig.lines[1].start_with?("class ::#{key.first}","module ::#{key.first}")
      old = sig.lines.map(&:chomp).find { _1.start_with?("  def #{key.last}: ") } or raise
      fresh = old.sub(/\buntyped #{row[:param]}(?=[,)])/,row[:type]+" "+row[:param].to_s)
      raise if old==fresh || data["evidence"].any? { _1["key"]==key }
      dst = File.join(out,rel)
      FileUtils.mkdir_p(File.dirname(dst))
      File.write(dst,sig.sub(old,fresh))
      data["evidence"] << {key:,before:old,after:fresh,boot:data["boot"],origin:row.merge(edges:edges.dup,
        assumes:"standard form_with builder and template delegation, full call inventory, standard request parsers; no outside, reflective or alternate builder calls; rebuild on source, boot or dispatch change")}
      edges << {dispatch:key}
      p fresh
    end
  end
  File.write(out+".json",JSON.generate(data))
end
