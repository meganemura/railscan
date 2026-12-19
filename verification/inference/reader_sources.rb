# frozen_string_literal: true
# Static source inventory only. Do not count it as generated RBS coverage.
require "prism"
require "digest"
require "json"
require_relative "option_domain"

def scan_class(node,path,sha)
  return [] unless Prism::StatementsNode === node.body
  body = node.body.body
  defs = body.grep(Prism::DefNode).reject(&:receiver)
  writes = defs.flat_map do |method|
    nodes = [method.body].compact
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.filter_map do |n|
      next unless n.class.name.start_with?("Prism::InstanceVariable") && !(Prism::InstanceVariableReadNode === n)
      expr = n.value if n.respond_to?(:value)
      match = OptionDomain.match(n) if Prism::InstanceVariableWriteNode === n
      {field:n.name,method:method.name,line:n.location.start_line,source:expr&.type,option:match&.fetch(:values)}
    end
  end
  body.grep(Prism::CallNode).flat_map do |n|
    next [] unless [:attr_reader,:attr_accessor].include?(n.name) && !n.receiver
    n.arguments.arguments.grep(Prism::SymbolNode).map do |arg|
      name = arg.unescaped
      sites = writes.select { _1[:field].to_s == "@#{name}" }
      reason = if n.name == :attr_accessor || defs.any? { _1.name.to_s == "#{name}=" }
                 :writer
               elsif sites.empty?
                 :unknown_origin
               elsif sites.size > 1
                 :multiple_writes
               elsif sites.first[:option]
                 :finite_options
               else
                 sites.first[:source] || :other
               end
      {path:,sha:,line:n.location.start_line,macro:n.name,name:,reason:,sites:}
    end
  end
end

root = ARGV.fetch(0)
files = Dir.glob("#{root}/{app,extras}/**/*.rb")
inventory = files.flat_map do |path|
  ast = Prism.parse_file(path)
  raise path unless ast.success?
  nodes = [ast.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  nodes.select { Prism::ClassNode === _1 || Prism::ModuleNode === _1 || Prism::SingletonClassNode === _1 }
    .flat_map { scan_class(_1,path.delete_prefix("#{root}/"),Digest::SHA256.file(path).hexdigest) }
end
puts JSON.pretty_generate({files:files.size,macros:inventory.map { _1[:macro] }.tally,reasons:inventory.map { _1[:reason] }.tally,inventory:})
