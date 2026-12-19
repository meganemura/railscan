# frozen_string_literal: true
require "digest"
require "prism"

module GuardCopy
  module_function

  # The copy and guard must be adjacent. Replace only the receiver
  # token, not other uses of either variable or the branch body.
  def normalize(source,boot,calls,contracts)
    tree = Prism.parse(source)
    return unless tree.success? && boot && contracts[:boot] == boot
    bytes = source.b
    patches = []
    nodes = [tree.value]
    nodes.each do |node|
      nodes.concat(node.compact_child_nodes)
      next unless Prism::StatementsNode === node
      node.body.each_cons(2) do |copy,branch|
        next unless Prism::LocalVariableWriteNode === copy && Prism::LocalVariableReadNode === copy.value
        next unless Prism::IfNode === branch || Prism::UnlessNode === branch
        test = branch.predicate
        next unless Prism::CallNode === test && !test.arguments && !test.safe_navigation? && !test.block
        read = test.receiver
        next unless Prism::LocalVariableReadNode === read && read.name == copy.value.name && read.depth == copy.value.depth
        next if copy.name == read.name || !copy.name.to_s.match?(/\A[a-z_][a-zA-Z0-9_]*\z/)
        values = {present?: ["true","false"],blank?: ["false","true"]}[test.name] or next
        targets = ["::ActiveRecord::Core","::NilClass"].map { _1+"#"+test.name.to_s }
        next unless targets.map { contracts[:values][_1] } == values
        matches = calls.select { _1[:line] == test.message_loc.start_line && _1[:name].to_s == test.name.to_s }
        next unless matches.one? && matches.first[:reached].sort == targets.sort && matches.first[:kind].to_s == "typed"
        loc = read.location
        patches << {start:loc.start_offset,stop:loc.end_offset,name:copy.name.to_s,copy:copy.location.start_offset,
          original:read.slice,dispatch:matches.first,targets:,values:}
      end
    end
    return if patches.empty?
    patches.sort_by { -_1[:start] }.each { |p| bytes[p[:start]...p[:stop]] = p[:name] }
    text = bytes.force_encoding(source.encoding)
    return unless Prism.parse(text).success?
    {text:,patches:,boot:,contracts:,source:Digest::SHA256.hexdigest(source),status: :conditional,
      assumptions:"ordinary locals, stable dispatch, no binding or source reflection, no asynchronous mutation"}
  end
end
