# frozen_string_literal: true
require_relative "aligned_exit"

module ForkTransport
  module_function
  def fork(fn)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    branch = fn.body.body.first
    return unless Prism::IfNode === branch && Prism::ElseNode === branch.subsequent
    return if branch.predicate.breadth_first_search { |n| n.type.to_s.include?("write") || Prism::BlockNode === n }
    arms = [branch.statements,branch.subsequent.statements].map do |body|
      return unless body&.body&.one?
      call = body.body.first
      return unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments
      params = call.arguments.arguments
      return unless params.all? { Prism::LocalVariableReadNode === _1 && _1.depth.zero? }
      [call,params.map(&:name)]
    end
    return unless arms.first.last==arms.last.last && arms.first.first.name!=arms.last.first.name
    arms.map(&:first)
  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,path,rel,out = ARGV
  d = JSON.parse(File.read(ledger))
  texts = d["sources"].to_h do |p,h|
    text = File.read(File.join(app,p))
    raise p unless Digest::SHA256.hexdigest(text)==h
    [p,text]
  end
  tree = Prism.parse(texts.fetch(path))
  raise unless tree.success?
  mod = tree.value.statements.body.first
  owner = mod.constant_path.slice
  defs = mod.body.body.grep(Prism::DefNode).reject(&:receiver)
  candidates = defs.filter_map { |fn| calls=ForkTransport.fork(fn); [fn,calls] if calls }
  raise unless candidates.one?
  fn,calls = candidates.first
  parent = d["evidence"].find { _1["key"]==[owner,"instance",fn.name.to_s] } or raise
  sig = File.read(File.join(dir,rel))
  raise unless sig.include?(parent["after"].rstrip)
  decl = RBS::Parser.parse_signature(sig).last.find { _1.name.to_s=="::"+owner }
  method = decl.members.grep(RBS::AST::Members::MethodDefinition).find { _1.name==fn.name && _1.kind==:instance }
  raise unless method.overloads.one?
  function = method.overloads.first.method_type.type
  params = function.required_keywords.merge(function.optional_keywords)
  calls.each do |call|
    dest = defs.select { _1.name==call.name }
    raise unless dest.one? && dest.first.parameters.requireds.size==call.arguments.arguments.size
    texts.each do |p,text|
      next unless text.include?(call.name.to_s)
      t = Prism.parse(text)
      raise p unless p.end_with?(".rb") && t.success?
      nodes = [t.value]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.grep(Prism::CallNode).each do |n|
        next unless n.name==call.name
        raise p unless p==path && n.location.start_offset==call.location.start_offset
      end
    end
    key = [owner,"instance",call.name.to_s]
    row = d["evidence"].find { _1["key"]==key } or raise
    old = row["after"].chomp
    raise unless sig.lines.one? { _1.include?("private def #{call.name}:") && _1.end_with?(old+"\n") }
    fresh = old.dup
    edges = []
    call.arguments.arguments.each_with_index do |arg,i|
      input = params.fetch(arg.name).type.to_s
      next if input.include?("untyped")
      label = dest.first.parameters.requireds.fetch(i).name
      next unless fresh.sub!(/(?<=[( ])untyped #{label}(?=[,)])/,"#{input} #{label}")
      edges << [arg.name,i,label,input]
    end
    raise if edges.empty?
    row["origin"]["fork"] = {parent:parent["key"],site:call.location.start_offset,edges:,
      assumes:"all keyword input contracts including defaults, normal predicate without rebinding or mutation, closed private dispatch. Withdraw on new caller, parent domain, argument order or predicate effect changes."}
    row["after"] = fresh
    sig = sig.sub(old,fresh)
    p edges
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(d))
end
