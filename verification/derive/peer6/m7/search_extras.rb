require "json"
require "prism"
require "rbs"
require "digest"
dir,mode=ARGV
path="verification/targets/lobsters/app/models/search.rb"
raise unless Digest::SHA256.file(path).hexdigest=="e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d"
src=File.read(path)
require File.expand_path(path)
defs=Prism.parse(src).value.statements.body.first.body.body.grep(Prism::DefNode)
def members(text)
  pairs=RBS::Parser.parse_signature(text).last.select{|d|d.name.to_s=="::Search"}.flat_map do |d|
    d.members.map do |m|
      raise unless m.kind==:instance && m.overloads.one?
      [m.name.to_s,[m.visibility,m.overloads.first.method_type]]
    end
  end
  raise unless pairs.to_h.size==pairs.size
  pairs.to_h
end
bundle=File.read("#{dir}/search_bundle.rbs")
raise unless Digest::SHA256.hexdigest(bundle)=="e2724c039f03d7517440d1d60ff8b5625fcf235ed0a6abe53c77d05948bbe08a"
prior=members(bundle)
missing=defs.reject{|d|prior.key?(d.name.to_s)}
raise unless defs.size==16 && missing.size==11
if !mode
  names=missing.map{|d|d.name.to_s}
  raise unless src.include?("@results_count = @results_count.count if @results_count.is_a? Hash") &&
    src.scan("@results_count = query.dup.count").size==2
  raise unless src.include?("tree.keys.first == :quoted") && src.include?("tree.keys.first == :term")
  s=Search.allocate
  raise unless s.flatten_title(extra:"x",term:"ok").nil?
  raise unless s.flatten_title(quoted:[{term:"ok"}])=='"ok"'
  e={names:,completeCount:true,closedKeys:false,stable:true}
  variants=[e,e.merge(closedKeys:true),e.merge(completeCount:false),e.merge(stable:false),e.merge(names:names.drop(1))]
  File.write("#{dir}/extra_inputs.json",JSON.generate(variants))
  exit
end
variants=5.times.map{|i|members(File.read("#{dir}/extra#{i}.rbs"))}
raise unless variants.map(&:size)==[11,11,9,0,0]
full,tight,cut=variants
raise unless (full.keys-cut.keys).sort==%w[page_count results_count]
raise unless full.fetch("flatten_title").last.type.return_type.to_s=="::String | nil" &&
  tight.fetch("flatten_title").last.type.return_type.to_s=="::String"
raise unless (full.keys&prior.keys).empty?
raise unless (prior.keys+full.keys).sort==(Search.public_instance_methods(false).map(&:to_s)+["initialize"]).sort
defs.each do |d|
  vis,t=full.merge(prior).fetch(d.name.to_s)
  m=vis==:private ? Search.instance_method(d.name) : Search.public_instance_method(d.name)
  raise unless (vis==:private)==(d.name==:initialize) && m.arity==t.type.required_positionals.size &&
    m.source_location==[File.expand_path(path),d.location.start_line]
end
require "action_controller"
raise unless ActionPack::VERSION::STRING=="8.1.4.1" && ActionController::Parameters.name=="ActionController::Parameters"
headers="module ::ActionController\nend\nclass ::ActionController::Parameters\nend\n"
raw=headers+bundle+File.read("#{dir}/extra0.rbs")
raise unless members(raw).keys.sort==(prior.keys+full.keys).sort
File.write("#{dir}/search_extended.rbs",raw)
p [defs.size,prior.size,full.size]
