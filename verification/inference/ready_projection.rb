# frozen_string_literal: true
require_relative "numeric_boundary"

# A call-site capability, kept separate from the class-wide reader.
module ReadyProjection
  module_function

  def emit(raw,source,boot,boundary,allocation)
    return unless boundary[:boot] == boot && boundary[:source] == Digest::SHA256.hexdigest(source)
    return unless allocation[:boot] == boot && allocation[:source] == boundary[:source] && allocation[:complete] &&
      allocation[:normal] && allocation[:standard] && allocation[:no_mutation]
    parsed = Prism.parse(source)
    return unless parsed.success? && parsed.value.statements.body.one?
    cls = parsed.value.statements.body.first
    return unless Prism::ClassNode === cls && !cls.superclass && Prism::ConstantReadNode === cls.constant_path
    owner = cls.constant_path.slice
    name = boundary[:field].to_s.delete_prefix("@")
    return unless allocation[:owner] == owner && allocation[:reader] == name
    members = cls.body.body
    return if members.grep(Prism::DefNode).any? { |fn| fn.name.to_s == name || fn.name == :new }
    readers = members.grep(Prism::CallNode).select { |node| node.name == :attr_reader && !node.receiver &&
      node.arguments&.arguments&.any? { |arg| Prism::SymbolNode === arg && arg.unescaped == name } }
    return unless readers.one? && allocation[:line] == readers.first.location.start_line
    return unless raw.lines.grep(/^class ::#{owner}$/).one? && !raw.include?("def self.new:")
    iface = "_Initialized#{owner}"
    constraint = raw[/def initialize: \((::\w+) value\)/,1] or return
    signature = "  def self.new: (#{constraint}) -> (::#{owner} & ::#{iface})"
    fragment = "interface ::#{iface}\n  def #{name}: () -> ::Integer\nend\n"
    text = raw.sub(/^class ::#{owner}$/) { "class ::#{owner}\n#{signature}" }+"\n"+fragment
    if ENV["PARAMETRIC"]
      return unless raw.include?("def #{name}: () ?{ (?) -> untyped } -> (::Integer | nil)")
      header = "class ::#{owner}[Number < ::Integer? = ::Integer?]"
      method = "  def self.new: (#{constraint}) -> ::#{owner}[::Integer]"
      text = raw.sub(/^class ::#{owner}$/) { header+"\n"+method }
        .sub(/(def #{name}: .* -> )\(::Integer \| nil\)$/) { $1+"Number" }
    end
    RBS::Parser.parse_signature(text)
    {text:,boundary:,allocation:,requires:"exact class construction and generated reader, no reassignment or reinitialization, unique interface name"}
  end
end

module ReadyProjection
  # Only project single-expression singleton wrappers over fresh reads.
  # Never use their own declared return as evidence for a body.
  def self.close_returns(projection, source, results, calls, diagnostics)
    fact = projection.fetch(:allocation)
    return unless fact[:source] == Digest::SHA256.hexdigest(source)
    owner = fact.fetch(:owner)
    text = projection.fetch(:text)
    proofs = []
    Prism.parse(source).value.statements.body.first.body.body.grep(Prism::DefNode).each do |fn|
      next unless Prism::SelfNode === fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
      expr = fn.body.body.first
      next unless Prism::CallNode === expr
      add = expr.name == :+
      next if add && (expr.block || !expr.arguments&.arguments&.one? || !(Prism::IntegerNode === expr.arguments.arguments.first))
      read = add ? expr.receiver : expr
      next unless Prism::CallNode === read && read.name.to_s == fact[:reader] && !read.block && !read.arguments
      ctor = read.receiver
      next unless Prism::CallNode === ctor && ctor.name == :new && !ctor.block && Prism::ConstantReadNode === ctor.receiver &&
        ctor.receiver.slice == owner && ctor.arguments&.arguments&.one? && Prism::StringNode === ctor.arguments.arguments.first
      next unless (fn.location.start_line..fn.location.end_line).none? { |l| diagnostics.include?(l) }
      hits = results.select { |r| r[:owner] == "::#{owner}" && r[:singleton] && r[:name].to_s == fn.name.to_s &&
        r[:line] == fn.location.start_line && r[:body_text] == expr.slice && r[:body] == "::Integer" }
      next unless hits.one?
      chain = [ctor,read]
      chain << expr if add
      targets = ["::#{owner}.new","::#{owner}##{read.name}","::Integer#+"]
      evidence = chain.each_with_index.map do |node,i|
        matches = calls.select { |c| c.name.to_s == node.name.to_s && c.line == node.message_loc.start_line }
        next unless matches.one? && matches.first.kind.to_s == "typed" && matches.first.reached == [targets[i]]
        [node.message_loc.start_offset,targets[i]]
      end
      next if evidence.include?(nil)
      pattern = /^(  def self\.#{Regexp.escape(fn.name.to_s)}: \(\) .* -> )(untyped|\(::Integer \| nil\))$/
      next unless text.lines.grep(pattern).one?
      proofs << {method:fn.name,previous:text[pattern,2],evidence:,body:hits.first}
      text = text.sub(pattern) { $1+"::Integer" }
    end
    RBS::Parser.parse_signature(text)
    projection.merge(text:,proofs:)
  end
end
