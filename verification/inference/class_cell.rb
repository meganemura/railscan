# frozen_string_literal: true
require_relative "writer_identity"
require "fileutils"
require "rbs"

module ClassCell
  module_function
  def write_type(node,tree)
    arg = node.arguments&.arguments
    return unless arg&.one? && !node.block
    value = arg.first
    return ["singleton(::#{value.slice})",nil] if value.slice.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/) &&
      (Prism::ConstantPathNode === value || Prism::ConstantReadNode === value)
    return unless Prism::InstanceVariableReadNode === value
    nodes = [tree]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    block = nodes.grep(Prism::BlockNode).find { |b| Prism::StatementsNode === b.body && b.body.body.include?(node) }
    return unless block
    index = block.body.body.index(node)
    return if index.zero?
    write = block.body.body[index-1]
    return unless Prism::InstanceVariableWriteNode === write && write.name==value.name
    ctor = write.value
    return unless Prism::CallNode === ctor && ctor.name==:new && !ctor.block && !ctor.arguments && Prism::ConstantReadNode === ctor.receiver
    mod = tree.statements.body.first
    return unless tree.statements.body.one? && Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    return unless mod.body.body.grep(Prism::ClassNode).one? { _1.constant_path.slice==ctor.receiver.slice }
    ["::#{mod.constant_path.slice}::#{ctor.receiver.slice}",write.location.start_offset]
  end

  def writes(texts,owner,writer)
    hits = []
    texts.each do |path,s|
      next unless s.include?(writer.chop)
      return if s.include?("@@#{writer.chop}")
      unless path.end_with?(".rb")
        return if s.match?(/\b#{writer.chop}\s*=(?!=)/)
        next
      end
      tree = Prism.parse(s)
      return unless tree.success?
      nodes = [tree.value]
      nodes.each { nodes.concat(_1.compact_child_nodes) }
      nodes.each do |n|
        next unless n.respond_to?(:name) && n.name.to_s==writer
        return unless Prism::CallNode === n && n.receiver&.slice==owner
        type,source = write_type(n,tree.value)
        return unless type
        hits << [path,n.location.start_offset,source,type]
      end
    end
    hits unless hits.empty?
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  texts = d.fetch("factory_scan").to_h do |p,h|
    s = File.read(File.join(app,p))
    raise unless Digest::SHA256.hexdigest(s)==h
    [p,s]
  end
  rows = d["evidence"]
  texts.each do |path,s|
    next unless path.end_with?(".rb") && s.include?("attr_accessor")
    WriterIdentity.collect(Prism.parse(s).value.statements) do |owner,writer,call|
      next unless call.name.to_s.end_with?("_accessor") && !call.block
      opts = call.arguments.arguments.last
      next unless Prism::KeywordHashNode === opts && opts.elements.one?
      default = opts.elements.first.value
      next unless Prism::ConstantPathNode === default && default.slice.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)+\z/)
      writes = ClassCell.writes(texts,owner,writer) or next
      types = (["singleton(::#{default.slice})"]+writes.map(&:last)).uniq
      file = owner.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
      sig = File.read(File.join(root,file))
      %w[instance singleton].each do |kind|
        dependency = rows.find { _1["key"]==[owner,kind,writer] } or next
        key = [owner,kind,writer.chop]
        next if rows.any? { _1["key"]==key }
        prefix = "  def #{kind=="singleton" ? "self." : ""}#{writer.chop}: "
        before = sig.lines.map(&:chomp).find { _1.start_with?(prefix) && _1.end_with?(" -> untyped") } or next
        after = before.delete_suffix("untyped")+"("+types.join(" | ")+")"
        sig = sig.sub(before){ after }
        rows << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
          "origin"=>{path:,writes:,types:,line:call.location.start_line,dependency:dependency["key"],
            assumes:"Standard class storage after initialization. Stable lexical constants, no external, inherited, dynamic or concurrent writes outside the scan. Revoke on test, source set, dispatch, boot or default changes."}}
        puts after
      end
      RBS::Parser.parse_signature(sig)
      FileUtils.mkdir_p(File.dirname(File.join(out,file)))
      File.write(File.join(out,file),sig)
    end
  end
  File.write(out+".json",JSON.generate(d))
end
