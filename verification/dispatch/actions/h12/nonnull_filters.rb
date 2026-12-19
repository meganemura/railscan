require "prism"
require "json"
require "digest"
root = ARGV.fetch(0)
hosts = JSON.parse(File.read("#{root}/concern_hosts.json"))
states = JSON.parse(File.read("#{root}/host_states.json"))
raise unless states["proof"] == Digest::SHA256.file("#{root}/concern_hosts.json").hexdigest
rows = []
states.fetch("changes").each do |change|
  next unless change["active"] && change["result"] == "::String?"
  name, key = change.values_at("name", "key")
  file = hosts.find { |h| h["name"] == name }.fetch("site").first
  src = File.read("#{root}/#{file}")
  tree = Prism.parse(src)
  raise if tree.failure?
  mod = tree.value.statements.body.grep(Prism::ModuleNode).find { |n| n.constant_path.slice == name }
  nodes = mod.body.body
  nodes.grep(Prism::DefNode).each do |method|
    next unless !method.receiver && method.body.is_a?(Prism::StatementsNode)
    guard, use = method.body.body
    next unless guard.is_a?(Prism::UnlessNode) && !guard.else_clause && guard.statements.slice == "return"
    call = guard.predicate
    next unless call.is_a?(Prism::CallNode) && call.name == :match? && !call.block
    regex = call.receiver
    next unless regex.is_a?(Prism::InterpolatedRegularExpressionNode) && regex.parts.size == 3
    first, middle, last = regex.parts
    next unless first.slice == '\A' && last.slice == '\z' && middle.is_a?(Prism::EmbeddedStatementsNode)
    constant = middle.statements.slice
    defs = nodes.grep(Prism::ConstantWriteNode).select { |n| n.name.to_s == constant }
    next unless defs.one? && defs.first.value.slice.match?(%r{\A/\[[a-zA-Z0-9_-]+\]\[[a-zA-Z0-9_-]+\]\{[0-9]+,[0-9]+\}/\z})
    next unless call.arguments.slice == "#{key}.to_s"
    next unless use.is_a?(Prism::LocalVariableWriteNode)
    # Only a literal prefix is evaluated before the repeated read.
    match = /\A"[^"#\\]*" \+ (#{Regexp.escape(key)})\.gsub\(/.match(use.value.slice)
    next unless match
    offset = use.value.location.start_offset + match.pre_match.bytesize + match[0].bytesize - ".gsub(".size - key.bytesize
    raise unless src.byteslice(offset, key.bytesize) == key
    rows << {file:, offset:, key:, name:, constant:, guard: guard.slice, owners: change["owners"],
             needs: %w[stable_reader no_intervening_write stable_constant standard_nil_to_s standard_match normal_return]}
  end
end
rows.reject! { |r| r[:needs].include?(ENV["HOLD"]) }
File.write("#{root}/nonnull_filters.json", JSON.pretty_generate(rows))
File.write("#{root}/nonnull_filters.tsv", rows.group_by { |r| r[:file] }.map do |file, group|
  lines = group.map { |r| [r[:offset], r[:key], "nonnull:::#{r[:name]}::_Shared"].join("\t") }
  [file, *lines].join("\n") + "\n\n" + File.read("#{root}/#{file}")
end.join("\0"))
p rows.size
