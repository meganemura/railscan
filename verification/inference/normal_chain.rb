# frozen_string_literal: true
require_relative "context_graph"
app,wide,out = ARGV
raise if File.exist?(out)
reports = %w[scarp steep].map { JSON.parse(File.read("#{wide}/#{_1}.json")).last }
raise unless reports.first.fetch("sources") == reports.last.fetch("sources")
indices = reports.map { |r| r["calls"].zip(r["expressions"]).group_by { _1.first.first } }
sigs = Inventory.index("#{wide}/sig")
env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
core = RBS::DefinitionBuilder.new(env:env)
def noarg?(m)
  f = m.type
  m.type_params.empty? && !m.block&.required && f.required_positionals.empty? &&
    f.trailing_positionals.empty? && f.required_keywords.empty? && RBS::Types::ClassInstance === f.return_type
end
def call_site(file,node)
  l = node.location
  [file,{"line"=>l.start_line,"column"=>l.start_character_column},
    {"line"=>l.end_line,"column"=>l.end_character_column},node.name.to_s]
end
def agreed(indices,site)
  a = indices.map { |idx| idx[site]&.map { |call,expr| [call,expr.take(3)] } }.uniq
  a.first.first if a.size == 1 && a.first&.size == 1 && a.first.first
end
normal = {}
joins = []
reports.first["sources"].each do |file,sha|
  path = "#{app}/#{file}"
  raise unless Digest::SHA256.file(path).hexdigest == sha
  tree = Prism.parse_file(path).value
  queue = [tree]
  queue.each { queue.concat(_1.compact_child_nodes) }
  queue.reverse_each do |expr|
    next unless Prism::CallNode === expr && Prism::CallNode === expr.receiver && !expr.block && !expr.safe_navigation?
    site = call_site(file,expr)
    recv = call_site(file,expr.receiver)
    hit = agreed(indices,site)
    next unless hit
    if expr.name == :+ && hit.first.last == ["::Array#+"]
      other = expr.arguments&.arguments
      next unless other&.one? && Prism::ArrayNode === other.first && other.first.elements.one?
      element = other.first.elements.first
      next unless Prism::CallNode === element
      dep = call_site(file,element)
      next unless normal[dep] && hit.last[2] == "::Array[#{normal[dep][:type]}]"
      contract = core.build_instance(RBS::TypeName.parse("::Array")).methods.fetch(:+).method_types.map(&:to_s)
      next unless contract == ["[U] (::array[U] other_array) -> ::Array[E | U]"]
      joins << {site:,dep:,contract:,type:hit.last[2]}
      next
    end
    next if expr.arguments || !%w[no_method untyped].include?(hit.first[1])
    if normal[recv]
      owner = normal[recv][:type]
      dep = recv
      failure = nil
    else
      origin = agreed(indices,recv)
      next unless origin && origin.first[1] == "typed" && hit.first[1] == "no_method"
      match = /\A\((::[\w:]+) \| nil\)\z/.match(origin.last[1].to_s)
      next unless match && hit.last[2] == origin.last[1]
      owner = match[1]
      dep = recv
      failure = "NoMethodError on nil"
      next if core.build_instance(RBS::TypeName.parse("::NilClass")).methods.key?(expr.name)
    end
    ds = sigs[[owner,:instance,expr.name]]
    if ds.one?
      sig,m = ds.first
      next if m.overloading?
      types = m.overloads.map(&:method_type)
      source = [sig,Digest::SHA256.file("#{wide}/sig/#{sig}").hexdigest]
    elsif ds.empty? && env.class_decls.key?(RBS::TypeName.parse(owner))
      method = core.build_instance(RBS::TypeName.parse(owner)).methods[expr.name]
      next unless method
      types = method.method_types
      source = ["core",RBS::VERSION,method.defined_in.to_s]
    else
      next
    end
    next unless types.one? && noarg?(types.first)
    type = types.first.type.return_type.to_s
    next unless Inventory.concrete?(type)
    normal[site] = {site:,dep:,failure:,owner:,type:,source:,contract:types.first.to_s}
  end
end
p normal.values.map { [_1[:site].last,_1[:owner],_1[:type]] }
p joins
File.write(out,JSON.pretty_generate({verified:false,normal:normal.values,joins:,sources:reports.first["sources"],
  diagnostics:reports.map { _1["entries"] },requires:"stable concrete dispatch, no method_missing recovery, conditional app RBS and core contracts",
  revoke:"rebuild on source, contract, checker result or dispatch changes"}))
if (candidate = ARGV[3])
  raise if File.exist?(candidate)
  FileUtils.cp_r(wide,candidate)
  joins.each do |j|
    file = j[:site].first
    rows = []
    Inventory.walk(Prism.parse_file("#{app}/#{file}").value,"",rows)
    matches = rows.select { |r| (expr = single(r)) && call_site(file,expr) == j[:site] }
    next unless matches.one?
    ds = sigs[matches.first[:key]]
    next unless ds.one?
    sig,m = ds.first
    text = m.location.source
    next unless text.end_with?(" -> untyped")
    path = "#{candidate}/sig/#{sig}"
    body = File.read(path)
    raise unless body.scan(text).one? && body.sub!(text,text.delete_suffix("untyped")+j[:type])
    RBS::Parser.parse_signature(body)
    File.write(path,body)
  end
end
