# frozen_string_literal: true
require_relative "aligned_exit"

module BranchSlotTransport
  module_function
  def derive(src,selector,keyword,pairs,allow_guard:false)
    tree = Prism.parse(src)
    return unless tree.success? && pairs.map(&:first).uniq.size == pairs.size
    mod = tree.value.statements.body.first
    return unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice
    defs = mod.body.body.grep(Prism::DefNode).reject(&:receiver)
    return unless defs.map(&:name).uniq.size == defs.size
    fn = defs.find { _1.name.to_s == selector }
    return unless fn && Prism::StatementsNode === fn.body && fn.body.body.one?
    params = fn.parameters&.keywords
    return unless params && params == fn.parameters.compact_child_nodes && params.any? { _1.name.to_s == keyword }
    branch = fn.body.body.first
    return unless Prism::IfNode === branch && Prism::ElseNode === branch.subsequent
    predicate = branch.predicate
    return unless Prism::CallNode === predicate && !predicate.block && !predicate.receiver &&
      predicate.arguments&.arguments.to_a.all? { Prism::LocalVariableReadNode === _1 && (allow_guard || _1.name.to_s != keyword) }
    index = AlignedExit.index(pairs)
    arms = [branch.statements,branch.subsequent.statements].map do |arm|
      return unless arm&.body&.one?
      call = arm.body.first
      decl,_ = AlignedExit.lookup(call,index)
      return unless decl && !call.receiver && decl == "::#{owner}##{call.name}"
      args = call.arguments&.arguments.to_a
      return unless args.all? { Prism::LocalVariableReadNode === _1 }
      pos = args.each_index.select { args[_1].name.to_s == keyword }
      return unless pos.one?
      target = defs.find { _1.name == call.name }
      formals = target&.parameters&.requireds
      return unless formals && formals == target.parameters.compact_child_nodes && formals.size == args.size
      param = formals[pos.first]
      return unless Prism::RequiredParameterNode === param
      [call.name.to_s,param.name.to_s,pos.first,call.location.start_offset]
    end
    [owner,arms] if arms.map(&:first).uniq.size == 2
  end
end

if $PROGRAM_NAME == __FILE__
  app,dir,ledger,aligned,path,rel,selector,keyword,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |file,sha|
    src = File.read(File.join(app,file))
    raise file unless Digest::SHA256.hexdigest(src)==sha
    [file,src]
  end
  rows = JSON.parse(File.read(aligned)).select { _1["path"] == path }
  raise unless rows.one? && rows.first["sha"] == data["sources"].fetch(path)
  owner,arms = BranchSlotTransport.derive(texts.fetch(path),selector,keyword,rows.first["pairs"])
  raise "open" unless arms
  sig = File.read(File.join(dir,rel))
  source = [owner,"instance",selector]
  parent = data["evidence"].find { _1["key"]==source }
  raise unless parent && sig.lines.map(&:chomp).include?(parent["after"])
  _,_,decls = RBS::Parser.parse_signature(sig)
  fn = decls.first.members.grep(RBS::AST::Members::MethodDefinition).find { _1.name.to_s == selector }
  raise unless fn.overloads.one?
  type = fn.overloads.first.method_type.type.optional_keywords.fetch(keyword.to_sym).type.to_s
  raise if type.include?("untyped")
  arms.each do |name,param,index,site|
    raise "other caller" unless texts.values.sum { _1.scan(/\b#{Regexp.escape(name)}\b/).size } == 2
    entry = data["evidence"].find { _1["key"]==[owner,"instance",name] }
    old = entry.fetch("after")
    raise unless old.start_with?("  private def #{name}: ") && sig.lines.map(&:chomp).count(old)==1
    fresh = old.sub(/untyped #{Regexp.escape(param)}(?=[,)])/,"#{type} #{param}")
    raise if old==fresh
    entry["after"] = fresh
    entry["origin"]["input_edge"] = {dispatch:source,keyword:,index:,site:,type:,assumes:"closed private callers, ordinary dispatch, no mutation via aliases or reflection"}
    sig = sig.sub(old,fresh)
    puts fresh
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig)
  File.write(out+".json",JSON.generate(data))
end
