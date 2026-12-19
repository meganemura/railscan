# frozen_string_literal: true
require_relative "aligned_exit"

module BoundedExit
  module_function

  def infer(fn,calls)
    return unless Prism::StatementsNode === fn.body
    body = fn.body.body
    if body.size == 1 && !fn.parameters
      call = body.first
      return unless AlignedExit.lookup(call,calls)==["::Digest::Class.hexdigest","::String"]
      return unless call.name==:hexdigest && call.receiver&.slice&.match?(/\A(?:::)?Digest::SHA(?:256|384|512)\z/)
      return unless call.arguments&.arguments&.size==1
      arg = call.arguments.arguments.first
      return unless Prism::StringNode === arg || Prism::InterpolatedStringNode === arg
      return if arg.breadth_first_search { |n| %i[return_node block_node yield_node rescue_node].include?(n.type) }
      return {result:"::String",rule:"Digest::Class.hexdigest on literal or interpolated string",sites:[call.location.start_offset]}
    end
    return unless body.size==2 && fn.parameters&.requireds&.size==1 && fn.parameters.compact_child_nodes.size==1
    param = fn.parameters.requireds.first
    return unless Prism::RequiredParameterNode === param
    write,branch = body
    return unless Prism::LocalVariableWriteNode === write && write.name!=param.name && Prism::IfNode === branch
    source = write.value
    return unless AlignedExit.lookup(source,calls)&.first=="::URI.parse" && source.receiver&.slice=="URI" && source.name==:parse
    return unless source.arguments&.arguments&.size==1
    arg = source.arguments.arguments.first
    return unless Prism::LocalVariableReadNode === arg && arg.name==param.name
    return if branch.predicate.breadth_first_search { |n| n.type.to_s.match?(/write|target|block|lambda|yield|forward|return|rescue/) }
    return unless Prism::ElseNode === branch.subsequent && branch.statements&.body&.size==1 && branch.subsequent.statements&.body&.size==1
    send,read = [branch.statements.body.first,branch.subsequent.statements.body.first]
    send,read = read,send if Prism::LocalVariableReadNode === send
    return unless Prism::LocalVariableReadNode === read && read.name==param.name
    return unless AlignedExit.lookup(send,calls)==["::URI::Generic#host","(::String | nil)"]
    return unless send.name==:host && !send.arguments && Prism::LocalVariableReadNode === send.receiver && send.receiver.name==write.name
    {param:param.name,bound:"::_ToStr",result:"(Input | ::String | nil)",rule:"URI.parse requires _ToStr; normal exits return the original input or URI#host",sites:[source.location.start_offset,send.location.start_offset]}
  end
end

if $PROGRAM_NAME==__FILE__
  root,ledger,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  JSON.parse(File.read(aligned)).each do |row|
    path = row["path"]
    next unless path.start_with?("app/models/")
    rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
    file = File.join(root,"sig/sigfactory",rel)
    next unless File.file?(file)
    src = File.read(File.join(root,path))
    raise unless data["sources"][path]==row["sha"] && Digest::SHA256.hexdigest(src)==row["sha"]
    tree = Prism.parse(src)
    next unless tree.success?
    calls = AlignedExit.index(row["pairs"].group_by(&:first).values.select { _1.size==1 }.flatten(1))
    sig = File.read(file)
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      owner = cls.constant_path.slice.delete_prefix("::")
      next unless sig.start_with?("#") && sig.lines[1].match?(/^class ::#{Regexp.escape(owner)}(?: |$)/)
      next unless Prism::StatementsNode === cls.body
      cls.body.body.grep(Prism::DefNode).each do |fn|
        next if fn.receiver && !(Prism::SelfNode === fn.receiver)
        proof = BoundedExit.infer(fn,calls) or next
        key = [owner,fn.receiver ? "singleton" : "instance",fn.name.to_s]
        next if data["evidence"].any? { _1["key"]==key }
        prefix = "  def #{fn.receiver ? 'self.' : ''}#{fn.name}: "
        old = prefix+"(#{proof[:param] ? "untyped "+proof[:param].to_s : ""}) ?{ (?) -> untyped } -> untyped"
        next unless sig.lines.map(&:chomp).count(old)==1
        fresh = old.sub(/untyped$/,proof[:result])
        fresh = fresh.sub("(untyped ","[Input < #{proof[:bound]}] (Input ") if proof[:param]
        sig = sig.sub(old,fresh)
        dst = File.join(out,rel)
        FileUtils.mkdir_p(File.dirname(dst))
        File.write(dst,sig)
        data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,
          origin:{path:,proof:,edges:[],alignment:Digest::SHA256.file(aligned).hexdigest,
            assumes:"standard library contracts, normal inputs within API domain, no redefinition or binding writes. Does not certify external callers; rebuild on source or contract change"}}
        p fresh
      end
    end
  end
  File.write(out+".json",JSON.generate(data))
end
