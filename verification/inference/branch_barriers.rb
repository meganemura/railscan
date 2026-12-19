# frozen_string_literal: true
# Source-only planning. No implied completeness, dispatch or type.
require "steep"
require "json"
require_relative "exit_gateway"
root,inventory = ARGV
rows = File.readlines(inventory).map { JSON.parse(_1) }
names = %w[render redirect_to]
focus = rows.select { |row| (row["leaves"]-names-%w[nil true_node false_node]).empty? && (row["leaves"] & names).any? }
cache = {}
nodes = lambda do |node|
  queue = [node]
  queue.each { |n| queue.concat(n.children.grep(Parser::AST::Node)) }
  queue
end
focus.each do |row|
  path = row.fetch("path")
  row["file_sha"] = Digest::SHA256.file(File.join(root,path)).hexdigest
  defs = cache[path] ||= nodes.call(Steep::Source.new_parser.parse(Parser::Source::Buffer.new(path,1,source:File.read(File.join(root,path)))))
  matching = defs.select { |n| n.type == :def && n.children.first.to_s == row["definition"] && n.loc.line == row["line"] }
  if !matching.one? || Digest::SHA256.hexdigest(matching.first.loc.expression.source) != row["source"]
    puts JSON.generate(row.merge(barriers:["source"]))
    next
  end
  body = matching.first.children.last
  all = nodes.call(body)
  obstacles = all.map(&:type).uniq & ExitGateway::FORBIDDEN
  early = all.select { _1.type == :return }
  queue = [body]
  while queue.any?
    n = queue.shift
    n = n.children.last while n&.type == :begin
    case n&.type
    when :if then queue.concat(n.children.drop(1))
    when :send
      receiver,name,*args = n.children
      obstacles << :non_direct if receiver || !names.include?(name.to_s) || args.empty?
      obstacles << :spread if args.any? { %i[splat forwarded_args block_pass].include?(_1.type) }
      obstacles << :domain unless GatewayAxioms.compatible?("::ActionController::Instrumentation",name,args)
    when nil,:nil,:true,:false
    else obstacles << :unknown
    end
  end
  puts JSON.generate(row.merge(barriers:obstacles.uniq,returns:early.map { _1.loc.line },status:"boot and checker pending"))
end
