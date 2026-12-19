# frozen_string_literal: true
require "active_support/all"
require "prism"
require "json"
require "digest"

root, ledger, dest = ARGV
rows = JSON.parse(File.read(ledger)).fetch("evidence").select { _1["after"].end_with?(" -> ::ActiveSupport::StringInquirer") }
readers = rows.map { _1["key"].last }
paths = Dir["#{root}/**/*.rb"].sort
files = paths.to_h { [_1.delete_prefix("#{root}/"),Digest::SHA256.file(_1).hexdigest] }
raise unless rows.any? && rows.all? { _1.dig("origin","manifest") == Digest::SHA256.hexdigest(files.to_json) }
names = paths.flat_map do |file|
  tree = Prism.parse_file(file)
  raise file unless tree.success?
  nodes = [tree.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  nodes.grep(Prism::CallNode).filter_map do |node|
    next unless Prism::CallNode === node.receiver && readers.include?(node.receiver.name.to_s)
    next unless !node.arguments && !node.block && /\A[a-z][a-z_0-9]*\?\z/.match?(node.name.to_s)
    klass = ActiveSupport::StringInquirer
    next if klass.method_defined?(node.name) || klass.private_method_defined?(node.name)
    value = node.name.to_s.delete_suffix("?")
    next unless value.inquiry.public_send(node.name) == true && "".inquiry.public_send(node.name) == false
    node.name
  end
end
File.open(dest,"wx") do |f|
  f.puts "# Conditional Rails API overlay. Only non-colliding zero-argument predicates."
  f.puts "class ::ActiveSupport::StringInquirer < ::String"
  names.uniq.sort.each { f.puts "  def #{_1}: () -> bool" }
  f.puts "end"
end
