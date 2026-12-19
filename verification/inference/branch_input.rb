# frozen_string_literal: true
require_relative "memo_scope"

module BranchInput
  module_function
  API = <<~RBS
    class ::FrontMatterParser::Parsed
      def content: () -> ::String
      def []: (::String) -> untyped
    end
  RBS
  TYPE = "::FrontMatterParser::Parsed"
  DECL = "::FrontMatterParser::Parser.parse_file"
  def contract(sources,closed:)
    return API if closed && sources.none? { |s| s.match?(/\bParsed\b|\b(?:loader|syntax_parser):/) }
    API.sub("content: () -> ::String","content: () -> untyped")
  end

  def paired(node,index,decl)
    k = [node.location.start_offset,node.location.end_offset,node.name.to_s]
    hits = index[k]
    hits && hits.size==1 && hits.first.drop(1).size==2 && hits.first.drop(1).all? { |x| x["kind"]=="typed" && x["method_decls"]==[decl] }
  end

  def transfer(write,branch,index,owner,contracts)
    return [] unless Prism::LocalVariableWriteNode === write && Prism::IfNode === branch
    source = write.value
    return [] unless Prism::CallNode === source && !source.block && !source.safe_navigation? && source.arguments&.arguments&.size==1
    rule = contracts.find { |decl,_| paired(source,index,decl) }
    return [] unless rule
    return [] if branch.predicate.breadth_first_search { |n| n.type.to_s.match?(/write|target|block|lambda|yield|forward|return|rescue/) }
    arms = [branch.statements]
    arms << branch.subsequent.statements if Prism::ElseNode === branch.subsequent
    arms.compact.filter_map do |stmts|
      send = stmts.body.first
      send = send.value if Prism::LocalVariableWriteNode === send
      next unless Prism::CallNode === send && !send.receiver && !send.block && send.arguments
      next unless paired(send,index,"::#{owner}.#{send.name}")
      args = send.arguments.arguments
      next unless args.all? { Prism::LocalVariableReadNode === _1 }
      args.each_with_index.filter_map do |a,i|
        next unless a.name==write.name && a.depth==write.depth
        {name:send.name.to_s,pos:i,argc:args.size,type:rule.last,decl:rule.first,source:source.location.start_offset,
         guard:branch.predicate.location.start_offset,site:send.location.start_offset}
      end
    end.flatten
  end
end

if $PROGRAM_NAME==__FILE__
  root,app,ledger,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  api = BranchInput.contract(texts.values,closed:ENV["HOLD_CONTENT"]!="1")
  raise unless File.read(File.join(app,"Gemfile.lock")).include?("    front_matter_parser (1.0.1)")
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  JSON.parse(File.read(aligned)).each do |row|
    path = row["path"]
    next unless path.start_with?("app/models/")
    rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
    file = File.join(root,"sig/sigfactory",rel)
    next unless File.file?(file)
    raise unless data["sources"][path]==row["sha"]
    tree = Prism.parse(texts.fetch(path))
    next unless tree.success? && tree.value.statements.body.one?
    cls = tree.value.statements.body.first
    next unless Prism::ClassNode === cls
    owner = cls.constant_path.slice.delete_prefix("::")
    sig = File.read(file)
    next unless sig.match?(/^class ::#{Regexp.escape(owner)}(?: |$)/)
    index = row["pairs"].group_by(&:first)
    nodes = [cls]
    nodes.each { |n| nodes.concat(n.compact_child_nodes) }
    hits = nodes.grep(Prism::StatementsNode).flat_map do |stmts|
      stmts.body.each_cons(2).flat_map { |w,b| BranchInput.transfer(w,b,index,owner,{BranchInput::DECL=>BranchInput::TYPE}) }
    end
    hits.group_by { _1[:name] }.each do |name,rows|
      next unless texts.values.sum { _1.scan(/\b#{Regexp.escape(name)}\b/).size }==rows.size+1
      next unless rows.map { _1.values_at(:pos,:argc,:type) }.uniq.size==1 && rows.map { _1[:site] }.uniq.size==rows.size
      defs = nodes.grep(Prism::DefNode).select { _1.name.to_s==name }
      next unless defs.size==1 && defs.first.parameters
      pos,argc,type = rows.first.values_at(:pos,:argc,:type)
      params = defs.first.parameters
      next unless params.requireds.size==argc && params.compact_child_nodes.size==argc && params.requireds.all? { Prism::RequiredParameterNode === _1 }
      key = [owner,"singleton",name]
      entry = data["evidence"].find { _1["key"]==key } or next
      old = entry["after"]
      prefix = "  private def self.#{name}: "
      next unless sig.lines.count { _1.chomp==prefix+old }==1
      param = params.requireds[pos].name
      fresh = old.sub(/\buntyped #{Regexp.escape(param)}(?=[,)])/,type+" "+param.to_s)
      next if fresh==old
      entry["after"] = fresh
      entry["origin"]["branch_input"] = {rows:,path:,gem:"front_matter_parser 1.0.1",gem_sha256:"bae298bda01db95788a4d6452f1670a3d198c6716c8d3727db9a95533deb7b7b",
        alignment:Digest::SHA256.file(aligned).hexdigest,api:Digest::SHA256.hexdigest(api),
        assumes:"normal file parse with built-in syntax; String content only under closed standard construction, closed private callers, no binding writes or reflection; withdraw on input, contract or dispatch change"}
      sig = sig.sub(prefix+old,prefix+fresh)
      dst = File.join(out,rel)
      FileUtils.mkdir_p(File.dirname(dst))
      File.write(dst,sig)
      File.write(File.join(out,"parsed_contract.rbs"),api)
      p [key,fresh]
    end
  end
  File.write(out+".json",JSON.generate(data))
end
