# frozen_string_literal: true
require_relative "caller_join"

module TapForward
  module_function
  def tap(fn,calls,contracts)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    tap = fn.body.body.first
    return unless Prism::CallNode === tap && tap.name == :tap && !tap.arguments && !tap.safe_navigation?
    decl,type = calls[[tap.location.start_offset,tap.location.end_offset,"tap"]]
    return unless decl=="::Kernel#tap" && type.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)
    inner,result = AlignedExit.lookup(tap.receiver,calls)
    return unless inner && result==type
    contract = contracts[AlignedExit.key(inner)]
    return unless contract && contract[:types].uniq==[type]
    block = tap.block
    return unless Prism::BlockNode === block && Prism::StatementsNode === block.body && block.body.body.one?
    return unless Prism::BlockParametersNode === block.parameters && block.parameters.locals.empty?
    params = block.parameters.parameters
    return unless params && params.compact_child_nodes.one? && Prism::RequiredParameterNode === params.requireds.first
    send = block.body.body.first
    return unless Prism::CallNode === send && !send.receiver && !send.block && send.arguments&.arguments&.one?
    read = send.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === read && read.depth.zero? && read.name==params.requireds.first.name
    {decl:,type:,inner:,contract:,block:read.name,site:tap.location.start_offset}
  end

  def solve(mod,owner,calls,contracts,texts,inputs)
    defs = mod.body.body.grep(Prism::DefNode).reject(&:receiver)
    known = inputs.dup
    results = {}
    edges = Hash.new { |h,k| h[k]=[] }
    defs.each do |fn|
      next unless Prism::StatementsNode === fn.body
      proof = tap(fn,calls,contracts)
      if proof
        send = fn.body.body.first.block.body.body.first
        results[fn.name] = proof
        sites = [send]
      else
        params = fn.parameters
        next unless params && params.compact_child_nodes.one? && Prism::RequiredParameterNode === params.requireds.first
        param = params.requireds.first.name
        sites = []
        fn.body.body.each do |n|
          stack = [n]
          stack.each { |child| stack.concat(child.compact_child_nodes) }
          break if stack.any? { |c| (c.respond_to?(:name) && c.name==param && !(Prism::LocalVariableReadNode === c)) || Prism::BlockNode === c }
          next unless Prism::CallNode === n && !n.receiver && n.arguments&.arguments&.one?
          arg = n.arguments.arguments.first
          sites << n if Prism::LocalVariableReadNode === arg && arg.name==param && arg.depth.zero?
        end
      end
      sites.each do |n|
        key = [n.location.start_offset,n.location.end_offset,n.name.to_s]
        next unless calls[key]&.first == "::#{owner}##{n.name}"
        edges[n.name] << {from:fn.name,site:key,tap:proof}
      end
    end
    loop do
      size = known.size
      edges.each do |name,rows|
        next if known.key?(name) || defs.count { _1.name == name } != 1
        next unless texts.sum { _1.scan(/(?<![[:alnum:]_])#{Regexp.escape(name)}(?![[:alnum:]_])/).size } == rows.size+1
        types = rows.map { |r| r.dig(:tap,:type) || known[r[:from]] }.uniq
        known[name] = types.first if types.size == 1 && types.first
      end
      break if known.size==size
    end
    [results,known.reject { |k,_| inputs.key?(k) },edges]
  end
end

if $PROGRAM_NAME == __FILE__
  root,app,ledger,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  dir = File.join(root,"sig/sigfactory")
  raise "missing boot RBS" unless File.directory?(dir)
  contracts = AlignedExit.contracts(dir)
  raise "empty boot RBS" if contracts.empty?
  JSON.parse(File.read(aligned)).each do |row|
    path = row["path"]
    next unless path.include?("/concerns/")
    rel = path.split("/concerns/").last.sub(/\.rb$/,".rbs")
    file = File.join(dir,rel)
    next unless File.file?(file)
    raise unless data["sources"][path]==row["sha"]
    tree = Prism.parse(texts.fetch(path))
    next unless tree.success? && tree.value.statements.body.one?
    mod = tree.value.statements.body.first
    next unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice.delete_prefix("::")
    sig = File.read(file)
    next unless sig.match?(/^module ::#{Regexp.escape(owner)}(?: |$)/)
    calls = {}
    row["pairs"].group_by(&:first).each do |k,hits|
      next unless hits.size == 1
      _,x,y = hits.first
      next unless x["kind"]=="typed" && x["method_decls"]&.one? && %w[kind method_decls return_type].all? { x[_1]==y[_1] }
      calls[k] = [x["method_decls"].first,x["return_type"]]
    end
    inputs = sig.scan(/^  private def (\w+[?!]?): \((::[A-Z][\w:]*) \w+\) /).to_h.transform_keys(&:to_sym)
    results,params,edges = TapForward.solve(mod,owner,calls,contracts,texts.values,inputs)
    (results.keys | params.keys).each do |name|
      key = [owner,"instance",name.to_s]
      next unless contracts[key]&.dig(:types)&.one?
      old = sig[/^  private def #{Regexp.escape(name)}: (\([^,()]+\) .*)$/,1] or next
      fresh = old.dup
      fresh.sub!(/\A\(untyped /,"("+params[name]+" ") if params[name]
      fresh.sub!(/-> untyped$/,"-> "+results[name][:type]) if results[name]
      next if fresh==old
      entry = data["evidence"].find { _1["key"]==key }
      next if entry && entry["after"]!=old
      unless entry
        entry = {"key"=>key,"before"=>old,"boot"=>data["boot"],"origin"=>{"edges"=>[]}}
        data["evidence"] << entry
      end
      entry["after"] = fresh
      origin = entry["origin"]
      origin["forwarding"] = {path:,result:results[name],inputs:edges[name],alignment:Digest::SHA256.file(aligned).hexdigest,
        assumes:"standard tap, complete private calls, stable dispatch, no reflection, external inputs or nonlocal writes; rebuild on source/boot/dispatch/contract changes"}
      if results[name]
        origin["edges"] << {dispatch:AlignedExit.key(results[name][:inner])}
      end
      origin["edges"].concat(edges[name].map { |r| {dispatch:[owner,"instance",r[:from].to_s]} })
      sig = sig.sub("  private def #{name}: #{old}","  private def #{name}: #{fresh}")
      dst = File.join(out,rel)
      FileUtils.mkdir_p(File.dirname(dst))
      File.write(dst,sig)
      p [key,fresh]
    end
  end
  File.write(out+".json",JSON.generate(data))
end
