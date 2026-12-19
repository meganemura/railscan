# frozen_string_literal: true
require_relative "tuple_query"
app,source,out = ARGV
raise if File.exist?(out)
reports = %w[scarp steep].map { JSON.parse(File.read("#{source}/#{_1}.json")).last }
raise unless reports.all? { _1["entries"].empty? }
rows = Inventory.measure(app,"#{source}/sig")
graph = JSON.parse(File.read("#{source}/graph.json"))
nodes = graph.fetch("nodes")
raise unless nodes.values.all? { |n| reports.all? { _1["sources"][n["path"]] == n["sha"] } }
FileUtils.cp_r(source,out)
changes = rows.filter_map do |r|
  next unless r[:decl]&.end_with?("-> untyped") && reports.all? { _1["sources"][r[:path]] == r[:sha] }
  query = tuple_query(r,reports)
  next unless query
  names,index,dispatch = query
  next unless dispatch.first == "::Array#map"
  dep = graph.fetch("changes").select do |change|
    owner,kind,name = JSON.parse(change["id"]).first
    kind == "instance" && "#{owner}##{name}" == dispatch.last
  end
  next unless dep.one?
  id = dep.first.fetch("id")
  tuples = nodes.fetch(id).fetch("answer").map do |type|
    arr = RBS::Parser.parse_type(type)
    next unless RBS::Types::ClassInstance === arr && arr.name.to_s == "::Array" && arr.args.one?
    tuple = arr.args.first
    tuple.types.map(&:to_s) if RBS::Types::Tuple === tuple && tuple.types.size == names.size
  end
  next if tuples.empty? || tuples.any?(&:nil?)
  bindings = tuples.transpose.map { _1.uniq.join(" | ") }
  result = "::Array[#{bindings.fetch(index)}]"
  path = "#{out}/sig/#{r[:file]}"
  text = File.read(path)
  raise unless text.scan(r[:decl]).one? && text.sub!(r[:decl],r[:decl].delete_suffix("untyped")+result)
  RBS::Parser.parse_signature(text)
  File.write(path,text)
  r.slice(:key,:site,:sha,:path).merge(index:,id:,dispatch:,tuples:,bindings:names.zip(bindings).to_h,result:)
end
p changes.map { [_1[:key],_1[:result]] }
p [Inventory.summary(rows),Inventory.summary(Inventory.measure(app,"#{out}/sig"))]
File.write("#{out}/tuple.json",JSON.pretty_generate({verified:false,changes:,
  assumes:"same graph inputs, exact dispatch, ordinary Array#map and tuple destructuring; no intervening mutations",
  revoke:"rebuild from graph and both checker reports on any source, contract or registration change"}))
