# frozen_string_literal: true
require "erb"
require "prism"
require "digest"

module WriteTemplate
  module_function
  # ERB is compiled, never evaluated. Even a single escape leaves
  # lifetime stability open. No uses does not imply global stability.
  def syntax(text,locals:[])
    normalized = text.gsub(/<%=(?=[^%\n]*\bdo\s*(?:\|[^|]*\|)?\s*%>)/, "<%")
    normalized = normalized.gsub(/(<%\s*case[^%]*%>)\s+(?=<%\s*when)/) { $1.delete_suffix("%>") + "\n" * $&.count("\n") + "%>" }
    ruby = ERB.new(normalized).src
    parsed = Prism.parse(ruby,scopes:[locals])
    return unless parsed.success?
    parsed.value
  end

  def obligations(text,field)
    root = syntax(text) or return
    queue = [[root,nil]]
    sites = []
    queue.each do |node,parent|
      queue.concat(node.compact_child_nodes.map { [_1,node] })
      next unless node.type.to_s.start_with?("instance_variable_") && node.name == field
      kind = if !(Prism::InstanceVariableReadNode === node)
        :write
      elsif Prism::CallNode === parent && parent.receiver.equal?(node) && parent.name == :each && parent.block
        :iteration
      else
        :escape
      end
      sites << [node.location.start_line-1,kind]
    end
    {sha:Digest::SHA256.hexdigest(text),sites:sites.sort,verified:false}
  end
end
