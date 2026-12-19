# frozen_string_literal: true
require_relative "terminal_scan"
module AdapterCollections
  module_function
  def key(tree,call,models)
    arg = call.arguments.arguments.first
    case arg
    when Prism::ConstantReadNode
      rows = tree.statements.body.grep(Prism::ClassNode).flat_map { _1.body.body.grep(Prism::ConstantWriteNode) }.select { _1.name==arg.name }
      return unless rows.one? && Prism::StringNode === rows.first.value
      [:constant,rows.first.location.start_offset]
    when Prism::LocalVariableReadNode
      return unless arg.depth.zero?
      block = tree.breadth_first_search { |n| Prism::CallNode === n && Prism::BlockNode === n.block && Prism::StatementsNode === n.block.body && n.block.body.body.include?(call) }
      return unless block
      idx = block.block.body.body.index(call)
      if idx.zero?
        return unless block.name==:each && Prism::ArrayNode === block.receiver && block.receiver.elements.all? { Prism::StringNode === _1 }
        return unless block.block.parameters.parameters.requireds.first.name==arg.name
        return [:each,block.location.start_offset]
      end
      write = block.block.body.body[idx-1]
      return unless Prism::LocalVariableWriteNode === write && write.name==arg.name
      value = write.value
      return [:assignment,write.location.start_offset] if Prism::StringNode === value
      return unless Prism::CallNode === value && !value.arguments && !value.block && !value.safe_navigation?
      recv = value.receiver
      return unless Prism::CallNode === recv && !recv.receiver && !recv.block && recv.arguments&.arguments&.one? && Prism::SymbolNode === recv.arguments.arguments.first
      candidates = models.select { _1["table"]==recv.name.to_s }
      return unless candidates.one?
      attrs = candidates.first["attributes"].select { _1["name"]==value.name.to_s }
      return unless attrs.one? && attrs.first["reads"]=="::String" && attrs.first["null"]==false
      [:fixture,write.location.start_offset,candidates.first["name"],attrs.first]
    end
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,boot,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  raise unless d["boot"]==Digest::SHA256.file(boot).hexdigest
  models = JSON.parse(File.read(boot))["models"]
  prior = d["evidence"].last
  o = prior["origin"]
  path = o["path"]
  files = d.fetch("factory_scan").to_h do |p,h|
    s = File.read(File.join(app,p))
    raise unless Digest::SHA256.hexdigest(s)==h
    [p,s]
  end
  owner = o["state"]["entries"].last["receiver"]
  tree = Prism.parse(files.fetch(path)).value
  cls = tree.statements.body.first.body.body.grep(Prism::ClassNode).find { _1.constant_path.slice==owner.split("::").last }
  init = cls.body.body.grep(Prism::DefNode).find { _1.name==:initialize }
  readers = cls.body.body.grep(Prism::CallNode).find { _1.name==:attr_reader }.arguments.arguments.map(&:unescaped)
  output = {}
  init.body.body.each do |n|
    next unless Prism::InstanceVariableWriteNode === n
    member = n.name.to_s.delete_prefix("@")
    next unless readers.include?(member)
    next if files.values.sum { _1.scan(/#{Regexp.escape(n.name.to_s)}\b/).size }!=1
    if n.value.slice=="{}"
      tuple = tree.breadth_first_search { |x| Prism::ArrayNode === x && x.location.start_offset==o["tuple"] }
      next unless tuple && files[path].include?(".#{member}[") && files[path].include?("#{member}.fetch(")
      keys = o["sites"].map do |p,(offset,_)|
        t = Prism.parse(files.fetch(p)).value
        call = t.breadth_first_search { |x| Prism::CallNode === x && x.location.start_offset==offset }
        proof = AdapterCollections.key(t,call,models)
        raise "#{p}:#{call.location.start_line}" unless proof
        [p,offset,proof]
      end
      output[member] = ["::Hash[::String, [::String, ::String]]",keys]
    elsif n.value.slice=="[]"
      writes = []
      valid = files.all? do |p,s|
        next true unless s.include?(member) && p.end_with?(".rb")
        nodes = [Prism.parse(s).value]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        nodes.grep(Prism::CallNode).all? do |c|
          next true unless Prism::CallNode === c.receiver && c.receiver.name.to_s==member
          next false unless %i[<< push].include?(c.name) && !c.block && c.arguments &&
            c.arguments.arguments.all? { Prism::StringNode === _1 }
          writes << [p,c.location.start_offset]
          true
        end
      end
      output[member] = ["::Array[::String]",writes] if valid && writes.any?
    end
  end
  file = AdapterYield.rel(owner)
  sig = File.read(File.join(root,file))
  output.each do |member,(type,proof)|
    key = [owner,"instance",member]
    raise if d["evidence"].any? { _1["key"]==key }
    before = sig.lines.map(&:chomp).grep(/^  def #{member}: .* -> untyped$/).fetch(0)
    after = before.delete_suffix("untyped")+type
    puts after
    sig = sig.sub(before){ after }
    d["evidence"] << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
      "origin"=>{path:,proof:,dependency:prior["key"],assumes:"Fresh initialized adapter, persisted test fixtures with schema invariants, only indexed writes. No alias, reflection, mutation through escaped readers or external producers. Revoke on setup, call set, script, declaration, fixture or schema change."}}
  end
  RBS::Parser.parse_signature(sig)
  FileUtils.mkdir_p(File.dirname(File.join(out,file)))
  File.write(File.join(out,file),sig)
  File.write(out+".json",JSON.generate(d))
end
