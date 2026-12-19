require_relative "exits"
require "fileutils"
root,prefix,saved,prior,dest = ARGV
raise if File.exist?(dest)
FileUtils.cp_r(prior,dest)
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
controllers=facts["controllers"].to_h { [_1["name"],_1] }
rows=JSON.parse(File.read(prefix+".json"))
by_location={}
nodes={}
rows.each do |r|
  next unless r["match"] && r["hosts"].any?
  src=File.binread("#{root}/#{r['path']}")
  raise unless Digest::SHA256.hexdigest(src)==r["sha"] && facts.dig("inputs","files",r["path"])==r["sha"]
  node=Prism.parse(src).value.breadth_first_search { Prism::DefNode === _1 && _1.name_loc.start_offset==r["byte"] }
  next if node.receiver || node.parameters
  file="#{prior}/#{r['file']}"
  next unless File.exist?(file)
  decl=RBS::Parser.parse_signature(File.read(file)).last.find { _1.respond_to?(:name) && _1.name.to_s==r["owner"] }
  methods=decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name==node.name && _1.kind==:instance }
  next unless methods.one? && methods.first.overloads.one?
  type=methods.first.overloads.first.method_type.type.return_type
  if type.is_a?(RBS::Types::Bases::Any)
    nodes[r]=node
    next
  end
  types=(type.is_a?(RBS::Types::Union) ? type.types : [type]).map(&:to_s)
  types=types.flat_map { _1=="bool" ? %w[true false] : [_1] }
  next unless (types-%w[::Integer ::String nil true false bool]).empty?
  key=[r["path"],node.location.start_line,node.name.to_s]
  raise if by_location.key?(key)
  by_location[key]={id:"#{r['owner']}##{node.name}@#{r['sha']}:#{r['byte']}",types:,hosts:r["hosts"]}
end
changes=nodes.filter_map do |row,n|
  plans=row["hosts"].map do |owner|
    defined=controllers.fetch(owner)["defined"]
    helpers={}
    defined.each do |name,loc|
      dep=by_location[[loc["path"],loc["line"],name]]
      next unless dep && dep[:hosts].include?(owner)
      helpers[name.to_sym]=dep
    end
    next if helpers.empty? || (defined.keys & (Exits::API.keys+Exits::BACK).map(&:to_s)).any?
    plan=Exits.new(helpers:).result(n)
    next unless plan[:type] && plan[:trace].any? { _1.first=="caller" }
    next if Exits.new.result(n)[:type]
    [owner,plan]
  end
  next unless plans.all?
  types=plans.flat_map { _1.last[:exits].filter_map { |e| e[:type] unless e[:kind]==:raise } }.uniq.sort
  next if types.empty?
  path="#{dest}/#{row['file']}"
  text=File.read(path)
  pattern=/^(  (?:private )?def #{Regexp.escape(row["name"])}: \(\) .* -> )untyped$/
  raise unless text.scan(pattern).one?
  text.sub!(pattern) { "#{$1}(#{types.join(' | ')})" }
  RBS::Parser.parse_signature(text)
  File.write(path,text)
  row.slice("owner","path","sha","byte","name").merge(types:,plans:)
end
p changes.map { [_1["owner"],_1["name"],_1[:types]] }
File.write(dest+".json",JSON.pretty_generate({changes:,verified:false,assumptions:["ordinary dispatch at all indexed hosts; inherited summaries remain valid; standard Rails response contracts"]}))
