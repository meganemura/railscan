require "json"
require "prism"
require "digest"

root = ARGV.fetch(0)
edges = []
%w[registrations regsym].each do |stage|
  audit = JSON.parse(File.read("#{root}/#{stage}-audit.json"))
  audit.fetch("changes").each do |entry|
    path, pos, _, name = entry.fetch("site")
    file = "#{root}/#{path}"
    tree = Prism.parse_file(file)
    raise if tree.failure?
    hits = tree.value.statements.body.select { |n| n.is_a?(Prism::ClassNode) || n.is_a?(Prism::ModuleNode) }.flat_map do |klass|
      calls = klass.body.body.grep(Prism::CallNode)
      if klass.is_a?(Prism::ModuleNode)
        calls = calls.select { |n| !n.receiver && n.name == :included && n.block }.flat_map { |n| n.block.body.body.grep(Prism::CallNode) }
      end
      calls.filter_map do |call|
        loc = call.message_loc
        [klass, call] if !call.receiver && call.name.to_s == name &&
          [loc.start_line, loc.start_column] == pos.values_at("line", "column")
      end
    end
    raise entry.inspect unless hits.one?
    klass, call = hits.first
    body = klass.body.body
    args = (call.arguments&.arguments || []).dup
    options = args.pop.slice if args.last.is_a?(Prism::KeywordHashNode)
    raise unless args.all? { |a| a.is_a?(Prism::SymbolNode) || a.is_a?(Prism::LambdaNode) }
    filters = args.map { |a| a.is_a?(Prism::SymbolNode) ? a.unescaped : a }
    raise if name == "validate" && %w[before after around].include?(filters.first)
    filters.unshift(call.block) if call.block
    filters.each_with_index do |filter, index|
      selector = filter if filter.is_a?(String)
      defs = body.grep(Prism::DefNode).select { |n| !n.receiver && n.name.to_s == selector }
      macros = body.grep(Prism::CallNode).select do |n|
        arg = n.arguments&.arguments&.first
        !n.receiver && n.name == :belongs_to && arg.is_a?(Prism::SymbolNode) && arg.unescaped == selector
      end
      targets = defs.map { |n| ["local", n.location.start_line] } + macros.map { |n| ["association", n.location.start_line] }
      targets << [filter.is_a?(Prism::LambdaNode) ? "lambda" : "block", filter.location.start_line] unless selector
      edges << {site: entry["site"], source: Digest::SHA256.file(file).hexdigest, reports: audit["pins"],
                registration: entry["after"], lexical: klass.constant_path.slice, included: klass.is_a?(Prism::ModuleNode), index:, selector:, options:, targets:,
                invalidate: %w[registration_order callback_chain guards halt subclass reload] +
                  (selector ? %w[lookup_prefix prepend visibility generated_methods] : %w[block_self arity]),
                unknown: "entry, guards and concrete receiver not closed"}
    end
  end
end
p [edges.map { |e| e[:site] }.uniq.size, edges.size, edges.map { |e| e[:targets].map(&:first) }.tally]
File.write("#{root}/filter_edges.json", JSON.pretty_generate(edges))
