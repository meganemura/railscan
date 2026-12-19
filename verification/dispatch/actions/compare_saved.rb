require "json"
require "digest"
require "rbs"
require "fileutils"
root,out,saved,boot = ARGV
boot ||= saved
read = ->(name) { JSON.parse(File.read("#{out}/#{name}.json")) }
rows = read.call("report").fetch("rows")
facts = JSON.parse(File.read("#{boot}/full/facts.json"))
inputs = facts.dig("inputs","files")
ns = facts["namespaces"].to_h { ["::"+_1["name"],_1] }
controllers = facts["controllers"].to_h { [_1["name"],_1] }
types = read.call("impact")["proofs"].to_h.transform_values { _1.fetch("type") }
read.call("routes")["added"].each { |k,v| types[k] = v.fetch("type") }
%w[memo finders split].each do |f|
  read.call(f)["added"].each do |r|
    types[r.values_at("owner","name")] = r.dig("plan","type") || r["decl"].split(" -> ").last[1...-1]
  end
end
counts = rows.map { _1.values_at("owner","name") }.tally
%w[default full].each do |mode|
  folder = "#{saved}/#{mode}/sig/sigfactory"
  sig = Hash.new { |h,k| h[k] = [] }
  Dir.glob("**/*.rbs",base:folder).each do |path|
    src = File.read("#{folder}/#{path}")
    next unless src.match?(/^(class|module) ::[\w:]+Controller\b/) || rows.any? { |r| src.include?("module "+r["owner"]+" ") }
    RBS::Parser.parse_signature(src).last.each do |c|
      next unless c.respond_to?(:members)
      c.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        next unless m.overloads.one?
        sig[[c.name.to_s,m.name.to_s,m.kind]] << [path,m.overloads.first.method_type.type.return_type]
      end
    end
  end
  changes = Hash.new { |h,k| h[k] = [] }
  log = rows.map do |r|
    key = r.values_at("owner","name")
    proposed = types[key]
    path = r["path"]
    raise unless Digest::SHA256.file("#{root}/#{path}").hexdigest == r["sha"]
    loc = controllers.dig(key.first,"defined",key.last)
    match = inputs[path] == r["sha"] && loc == {"path"=>path,"line"=>r["line"]}
    hosts = controllers.filter_map { |who,c| who if c.dig("defined",key.last) == {"path"=>path,"line"=>r["line"]} }
    if ns.dig(key.first,"kind") == "module"
      match = inputs[path] == r["sha"] && hosts.any? && ns[key.first]["defined_methods"].any? { _1["name"] == key.last }
    end
    matches = sig[key+[r["instance"] ? :instance : :singleton]]
    file,ret = matches.first if matches.one?
    status = if !match || counts[key] != 1 || !r["instance"]
      "binding"
    elsif !ret
      "signature"
    elsif !ret.is_a?(RBS::Types::Bases::Any)
      "existing"
    elsif !proposed
      "unknown"
    else
      changes[file] << [ret.location.start_pos,ret.location.end_pos,"(#{proposed})"]
      "add"
    end
    r.slice("owner","name","path","line","sha","byte","reason","unsupported").merge(
      status:,hosts:,loc:,match:,file:,old:ret&.to_s,proposed:)
  end
  dest = "#{out}/#{File.basename(saved)}-#{mode}"
  FileUtils.mkdir_p(dest)
  changes.each do |file,edits|
    src = File.read("#{folder}/#{file}")
    edits.sort.reverse_each do |a,b,t|
      raise unless src[a...b] == "untyped"
      src[a...b] = t
    end
    RBS::Parser.parse_signature(src)
    FileUtils.mkdir_p(File.dirname("#{dest}/#{file}"))
    File.write("#{dest}/#{file}",src)
  end
  p [mode,log.size,log.group_by { !!_1[:proposed] }.transform_values { |rs| rs.map { _1[:status] }.tally }]
  p log.select { _1[:status] == "binding" }.take(2).map { _1.values_at("name","line",:loc) }
  File.write("#{out}/#{File.basename(saved)}-#{mode}.json",JSON.pretty_generate(log))
end
