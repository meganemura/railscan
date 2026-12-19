# frozen_string_literal: true
require_relative "memo_scope"

module ValidatedElements
  module_function
  def single(s)
    s.body.first if Prism::StatementsNode === s && s.body.size==1
  end
  def rejects(s,field)
    call = single(s)
    Prism::CallNode === call && call.name==:add && call.receiver&.slice=="errors" &&
      !call.safe_navigation? && !call.block && call.arguments&.arguments&.first&.slice==":"+field
  end
  def conjunct(n)
    Prism::AndNode === n ? conjunct(n.left) : n
  end
  def guard(fn)
    return unless fn && fn.parameters&.requireds&.size==1 && fn.parameters.compact_child_nodes.size==1
    arg = fn.parameters.requireds.first
    return unless Prism::RequiredParameterNode === arg
    body = fn.body
    if Prism::BeginNode === body
      r = body.rescue_clause
      return if body.ensure_clause || body.else_clause || !r || r.subsequent || !(Prism::FalseNode === single(r.statements))
      body = body.statements
    end
    branch = single(body)
    return unless Prism::IfNode === branch && !branch.subsequent
    check = conjunct(branch.predicate)
    return unless Prism::CallNode === check && check.name==:is_a? && !check.safe_navigation? && !check.block
    return unless Prism::LocalVariableReadNode === check.receiver && check.receiver.name==arg.name
    return unless check.arguments&.arguments&.size==1 && check.arguments.arguments.first.slice=="String"
    check.location.start_offset
  end
  def proof(cls,field)
    nodes = cls.body.body
    defs = nodes.grep(Prism::DefNode).reject(&:receiver).group_by(&:name)
    nodes.grep(Prism::CallNode).each do |hook|
      next unless hook.name==:validate && !hook.receiver && !hook.block && hook.arguments&.arguments&.size==1
      symbol = hook.arguments.arguments.first
      next unless Prism::SymbolNode === symbol
      fns = defs[symbol.unescaped.to_sym]
      next unless fns&.size==1
      branch = single(fns.first.body)
      next unless Prism::IfNode === branch && rejects(branch.statements,field)
      pred = branch.predicate
      pred = pred.left if Prism::OrNode === pred && Prism::OrNode === pred.left
      next unless Prism::OrNode === pred && pred.left.slice=="!#{field}.is_a?(Array)" && pred.right.slice=="#{field}.empty?"
      other = branch.subsequent
      next unless Prism::IfNode === other && !other.subsequent && rejects(other.statements,field)
      neg = other.predicate
      next unless Prism::CallNode === neg && neg.name==:! && !neg.block && !neg.arguments
      all = neg.receiver
      next unless Prism::CallNode === all && all.name==:all? && !all.arguments && !all.safe_navigation? && all.receiver&.slice==field
      next unless Prism::BlockNode === all.block && Prism::ItParametersNode === all.block.parameters
      check = single(all.block.body)
      next unless Prism::CallNode === check && !check.receiver && !check.block && check.arguments&.arguments&.size==1
      next unless Prism::ItLocalVariableReadNode === check.arguments.arguments.first
      guards = defs[check.name]
      next unless guards&.size==1 && (site=guard(guards.first))
      return {field:,validator:symbol.unescaped,element_check:check.name.to_s,sites:[hook,branch,other,check].map { _1.location.start_offset }+[site],
        post:"nonempty Array[String]",requires:"successful validation, stable standard JSON array and String, no error clearing, callback bypass, dirty writes, legacy rows, custom dispatch or local constant shadowing"}
    end
    nil
  end

  def uses(cls,proof,texts)
    field = proof.fetch(:field)
    defs = cls.body.body.grep(Prism::DefNode).reject(&:receiver)
    defs.filter_map do |fn|
      tail = single(fn.body) or next
      if Prism::CallNode === tail && tail.receiver&.slice=="self.class" && !tail.block && !tail.safe_navigation? &&
          tail.arguments&.arguments&.size==1 && tail.arguments.arguments.first.slice=="#{field}.first"
        next unless Prism::CallNode === tail.arguments.arguments.first.receiver
        next unless tail.arguments.arguments.first.receiver.receiver.nil?
        {kind:"first",method:fn.name.to_s,target:tail.name.to_s,site:tail.location.start_offset}
      elsif Prism::OrNode === tail
        call = tail.right
        next unless Prism::CallNode === call && call.name==:any? && !call.arguments && !call.safe_navigation?
        next unless Prism::CallNode === call.receiver && !call.receiver.receiver && call.receiver.slice==field
        next unless Prism::BlockNode === call.block && Prism::ItParametersNode === call.block.parameters
        send = single(call.block.body)
        next unless Prism::CallNode === send && !send.receiver && !send.block && send.arguments&.arguments&.size==2
        a,b = send.arguments.arguments
        next unless Prism::ItLocalVariableReadNode === a && Prism::LocalVariableReadNode === b
        next unless texts.sum { _1.scan(/(?<!\w)#{Regexp.escape(send.name)}(?!\w)/).size }==2
        {kind:"any",method:send.name.to_s,site:send.location.start_offset}
      end
    end
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,facts,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise unless Digest::SHA256.file(facts).hexdigest==data["boot"]
  models = JSON.parse(File.read(facts)).fetch("models").to_h { [_1["name"],_1] }
  texts = data.fetch("sources").to_h do |path,sha|
    src = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(src)==sha
    [path,src]
  end
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  texts.each do |path,src|
    next unless path.start_with?("app/models/") && path.end_with?(".rb") && src.include?("validate ")
    rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
    file = File.join(root,"sig/sigfactory",rel)
    next unless File.file?(file)
    sig = File.read(file)
    tree = Prism.parse(src)
    raise path unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice
      next unless models[owner] && sig.lines[1].start_with?("class ::#{owner} <")
      models[owner].fetch("attributes").each do |attr|
        next unless attr["type"]=="ActiveRecord::Type::Json"
        proof = ValidatedElements.proof(cls,attr["name"]) or next
        ValidatedElements.uses(cls,proof,texts.values).each do |use|
          key = [owner,"instance",use[:method]]
          next if data["evidence"].any? { _1["key"]==key }
          deps = []
          if use[:kind]=="first"
            target = [owner,"singleton",use[:target]]
            entry = data["evidence"].find { _1["key"]==target }
            next unless entry && entry["after"].include?("[Input < ::_ToStr] (Input ") && entry["after"].end_with?("-> (Input | ::String | nil)") && sig.include?(entry["after"])
            deps << {dispatch:target}
            old = sig.lines.map(&:chomp).find { _1=="  def #{use[:method]}: () ?{ (?) -> untyped } -> untyped" } or next
            fresh = old.sub(/untyped$/,"(::String | nil)")
          else
            old = sig.lines.map(&:chomp).find { _1.start_with?("  private def #{use[:method]}: (untyped ") } or next
            fresh = old.sub("(untyped ","(::String ")
          end
          sig = sig.sub(old,fresh)
          dst = File.join(out,rel)
          FileUtils.mkdir_p(File.dirname(dst))
          File.write(dst,sig)
          data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,
            origin:{path:,proof:,use:,column:attr,edges:deps,assumes:"only validated receiver at this use; external and unvalidated receivers remain obligations; no global reader narrowing"}}
          p fresh
        end
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
