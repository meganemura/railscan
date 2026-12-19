# frozen_string_literal: true
require_relative "inventory"
require "open3"
require "fileutils"

def fragments(body)
  return unless Prism::StatementsNode === body && body.body.one?
  expr = body.body.first
  return ["literal"] if Prism::StringNode === expr
  return unless Prism::InterpolatedStringNode === expr
  whitelist = %i[embedded_statements_node statements_node call_node arguments_node
    string_node self_node local_variable_read_node]
  expr.parts.map do |part|
    next "literal" if Prism::StringNode === part
    return unless Prism::EmbeddedStatementsNode === part
    return if part.breadth_first_search { |node| !whitelist.include?(node.type) }
    "expression"
  end
end
# Early method returns through interpolation escape the string builder.
bad = Prism.parse('def f; "prefix #{return 3}"; end')
raise unless bad.success? && fragments(bad.value.statements.body.first.body).nil?
root,stage,out = ARGV
src = "#{stage}/sig"
manifest = JSON.parse(File.read("#{stage}/manifest.json"))
def hashes(dir)
  Dir.glob("**/*.rbs",base:dir).sort.to_h { [_1,Digest::SHA256.file("#{dir}/#{_1}").hexdigest] }
end
raise unless hashes(src) == manifest.fetch("outputs")
raise unless Digest::SHA256.file("#{root}/.sigfactory/facts.json").hexdigest == manifest.fetch("facts")
raise unless Digest::SHA256.file("#{root}/test/support/receipt_printer.rb").hexdigest == manifest.fetch("printer")
rows = Inventory.measure(root,src)
raise unless rows.map { _1.slice(:key,:types,:status,:site,:file) }.to_json ==
  manifest.fetch("declarations").to_json
rows.each { raise unless _1[:sha] == manifest.fetch("sources").fetch(_1[:path]) }
targets = rows.filter_map do |r|
  parts = fragments(r[:node].body)
  next unless parts
  raise unless ["::String","untyped"].include?(r[:types].last)
  r.merge(parts:parts)
end
Dir.mkdir(out)
file = "#{out}/strings.json"
File.write(file,JSON.generate(targets.map { _1[:parts] } + [["return"],["unknown"]]))
log,ok = Open3.capture2("lean","--run","#{__dir__}/StringBody.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*targets.size+[false,false]
dst = "#{out}/sig"
FileUtils.cp_r(src,dst)
targets.group_by { _1[:file] }.each do |path,group|
  text = File.read("#{src}/#{path}")
  locs = group.map { _1[:member].overloads.first.method_type.type.return_type.location }
  locs.sort_by(&:start_pos).reverse_each { text[_1.start_pos..._1.end_pos] = "::String" }
  RBS::Parser.parse_signature(text)
  File.write("#{dst}/#{path}",text)
end
after = Inventory.measure(root,dst)
keys = targets.map { _1[:key] }
rows.zip(after).each do |r,s|
  expected = r[:types].dup
  expected[-1] = "::String" if keys.include?(r[:key])
  raise unless r[:key] == s[:key] && expected == s[:types]
end
# Preserve the original exception evidence, including unknowns.
File.write("#{out}/evidence.json",JSON.pretty_generate(
  verified:false,source_manifest:Digest::SHA256.file("#{stage}/manifest.json").hexdigest,
  normal_results:targets.map { _1.slice(:key,:site,:path,:sha,:parts) },
  outputs:hashes(dst),original_paths:manifest.fetch("plans"),summary:Inventory.summary(after)))
p [keys.size,Inventory.summary(after)]
