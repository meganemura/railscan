# frozen_string_literal: true
require_relative "inventory"
require "open3"
require "action_controller"
require "active_support/cache"
require "active_support/time"
require "active_record"
require "mail"

root,lock,prior,out,*cut = ARGV
sha = ->(path) { Digest::SHA256.file(path).hexdigest }
raise unless sha.call(lock) == "ada271e42a3f578e26c4efcb009f0a6f2ce2d4f5a0b2839739d30840a38b6ba8"
versions = File.read(lock).scan(/^    ([\w-]+) \(([^)]+)\)$/).to_h
if Gem.loaded_specs["nokogiri"]
  nok=Gem.loaded_specs.fetch("nokogiri")
  identity="    nokogiri (#{nok.version}-#{nok.platform})"
  versions["nokogiri"]=nok.version.to_s if File.readlines(lock,chomp:true).include?(identity)
end
rbs = "#{prior}/assembled.rbs"
report = JSON.parse(File.read("#{prior}/report.json"))
raise unless report.fetch("output") == sha.call(rbs)
missing = report.fetch("missing_external")
app = {}
Dir.glob("#{root}/app/**/*.rb").sort.each do |file|
  ast = Prism.parse_file(file)
  raise file unless ast.success?
  ast.value.statements.body.grep(Prism::ClassNode).each do |d|
    next unless Prism::ConstantReadNode === d.constant_path
    k = "::#{d.constant_path.slice}"
    (app[k] ||= []) << [file,d]
  end
end
providers = {}
visiting = []
build = lambda do |key|
  next if providers.key?(key) || %w[::String ::Object].include?(key)
  raise "cycle" if visiting.include?(key)
  visiting << key
  name = key.delete_prefix("::")
  parent = name.split("::")[0...-1].join("::")
  deps = parent.empty? ? [] : ["::#{parent}"]
  if app.key?(key)
    raise "multiple definitions" unless app[key].one?
    file,d = app[key].first
    kind = "class"
    sup = d.superclass&.slice
    raise unless sup&.match?(/\A[A-Z]\w*(::[A-Z]\w*)*\z/)
    origin = file.delete_prefix("#{root}/")
    witness = [origin,d.location.start_line,sha.call(file)]
  else
    obj = name.split("::").reduce(Object) { |o,k| o.const_get(k,false) }
    raise "noncanonical" unless Module === obj && obj.name == name
    file,line = Object.const_source_location(name)
    spec = Gem.loaded_specs.values.find { file.start_with?(_1.full_gem_path+"/") }
    raise "lock mismatch" unless spec && versions.fetch(spec.name) == spec.version.to_s
    origin = spec.full_name
    witness = [file.delete_prefix(spec.full_gem_path+"/"),line,sha.call(file)]
    kind = Class === obj ? "class" : "module"
    sup = obj.superclass.name if Class === obj && obj.superclass != Object
  end
  deps << "::#{sup}" if sup && !%w[String Object].include?(sup)
  deps.each { build.call(_1) }
  providers[key] = {name:key,kind:kind,superclass:sup,deps:deps,origin:origin,witness:witness}
  visiting.pop
end
missing.each_key { build.call(_1) }
raise unless (cut - providers.values.map { _1[:origin] }).empty?
Dir.mkdir(out)
file = "#{out}/names.json"
File.write(file,JSON.pretty_generate(providers.values.reverse))
rule = "#{__dir__}/NameClosure.lean"
log,ok = Open3.capture2("lean","--run",rule,file,*cut)
raise log unless ok.success?
live = JSON.parse(log.lines.last)
expected = []
providers.each_value { |p| expected << p[:name] if !cut.include?(p[:origin]) && (p[:deps]-expected).empty? }
raise unless live == expected.reverse
decls = expected.map do |k|
  p = providers.fetch(k)
  "#{p[:kind]} #{k}#{p[:superclass] ? " < ::#{p[:superclass]}" : ""}\nend\n"
end.join
dir = "#{out}/sig"
Dir.mkdir(dir)
candidate = "#{dir}/candidate.rbs"
File.write(candidate,decls + File.read(rbs))
loader = RBS::EnvironmentLoader.new
%w[pathname net-http bigdecimal].each { loader.add(library:_1) }
loader.add(path:Pathname(candidate))
env = RBS::Environment.from_loader(loader).resolve_type_names
residual = missing.reject { |key,_| env.type_name?(RBS::TypeName.parse(key)) }
raise unless residual.keys.sort == (missing.keys-live).sort
validation,status = Open3.capture2e("rbs","-r","pathname","-r","net-http","-r","bigdecimal","-I",dir,"validate")
File.write("#{out}/validation.log",validation)
raise validation.lines.first(5).join unless status.success? == residual.empty?
stats = {input:sha.call(rbs),output:sha.call(candidate),lock:sha.call(lock),cut:cut,rule:sha.call(rule),
  rbs:RBS::VERSION,lean:log,missing:residual,valid:status.success?,added_slots:0,verified:[]}
File.write("#{out}/closure.json",JSON.pretty_generate(stats))
p stats.except(:lean,:rule,:lock,:input)
