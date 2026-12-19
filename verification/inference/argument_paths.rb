# frozen_string_literal: true
require "json"
require "prism"
require "digest"

# Rebuild direct value edges without relying on optional checker argument
# metadata. These are review candidates, never automatic type losses.
app,file,out = ARGV
report = JSON.parse(File.read(file)).last
pairs = report.fetch("calls").zip(report.fetch("expressions"))
groups = pairs.group_by { _1.first.first }
edges = {}
sources = {}
groups.keys.map(&:first).uniq.each do |path|
  source = File.read("#{app}/#{path}")
  sources[path] = Digest::SHA256.hexdigest(source)
  root = Prism.parse(source)
  raise unless root.success?
  candidates = Hash.new { |h,k| h[k] = [] }
  root.value.breadth_first_search do |node|
    if Prism::CallNode === node
      loc = node.location
      finish = if report["reader"] == "Sigfactory::ScarpProject" && Prism::BlockNode === node.block
                 node.closing_loc || node.arguments&.location || node.message_loc || loc
               else
                 loc
               end
      key = [path,{"line"=>loc.start_line,"column"=>loc.start_character_column},
             {"line"=>finish.end_line,"column"=>finish.end_character_column},node.name.to_s]
      candidates[key] << node
    end
    false
  end
  by_node = {}
  candidates.each do |key,nodes|
    by_node[nodes.first] = key if nodes.one? && groups[key]&.one?
  end
  by_node.each do |node,key|
    operands = [["receiver",node.receiver]]
    node.arguments&.arguments&.each_with_index { |arg,i| operands << [i,arg] }
    edges[key] = operands.filter_map do |role,expr|
      expr = expr.body.body.first while Prism::ParenthesesNode === expr && Prism::StatementsNode === expr.body && expr.body.body.one?
      child = by_node[expr]
      [role,child] if child
    end
  end
end
unmatched = groups.keys - edges.keys
paths = {}
loop do
  n = paths.size
  edges.each do |key,children|
    next unless groups.fetch(key).first.last.first == "specified"
    uses = children.filter_map do |role,child|
      _,expr = groups.fetch(child).first
      if expr[1].to_s.match?(/\b(?:untyped|top)\b/) || expr.first == "unresolved" || paths.key?(child)
        {role:,child:,grade:expr.first,type:expr[1]}
      end
    end
    paths[key] = uses unless uses.empty?
  end
  break if paths.size == n
end
review = paths.map { |key,deps| {site:groups.fetch(key).first,deps:} }
p [report["reader"],pairs.size,edges.size,unmatched.size,review.size,
   review.map { _1[:site].first.first.last }.tally]
File.write(out,JSON.pretty_generate({reader:report["reader"],sources:,unmatched:,review:,
  limits:"only direct call arguments/receivers, no locals, keyword decomposition, block flows or interprocedural edges. Dependence alone does not invalidate a return."}))
