# Counterfactual only. Never infer effects from matching names in production.
require "sigfactory"
require "sigfactory/scarp_project"
require "sigfactory/changed_reads"
include Sigfactory
%w[allbool check1764].each do |app|
  files=JSON.parse(File.read("../dispatch-scarp/tmp/#{app}-baseline-on.json"))["files"].select{|f|f["kind"]=="ruby"}
  calls=files.flat_map{|f|ScarpProject.calls_from(f)}
  texts=files.to_h{|f|[f["path"],File.read("../dispatch1526/tmp/#{app}/#{f["path"]}")]}
  metadata=Set.new
  pure=Set.new
  Dir.glob("../dispatch1526/tmp/#{app}/sig/sigfactory/**/*.rbs").each do |path|
    RBS::Parser.parse_signature(File.read(path)).last.each do |decl|
      next unless decl.respond_to?(:members)
      decl.members.each do |m|
        next unless RBS::AST::Members::MethodDefinition===m
        id="#{decl.name}##{m.name}"
        metadata<<id if m.kind==:instance
        pure<<id if m.annotations.any?{|a|a.string=="pure"}
      end
    end
  end
  candidates=pure.grep(/::_Unsaved#/).map{|id|id.sub("::_Unsaved#","#")}.to_set & metadata & calls.flat_map(&:reached).to_set
  run=->(extra){ChangedReads.of(texts,calls,pure,pure|extra)}
  base=run.call(Set.new)
  after=run.call(candidates)
  raise unless run.call(Set.new)==base
  if ENV["TRACE"] && app=="allbool"
    audit=(base-after).map do |read|
      local=calls.select{|c|c.path==read.path && (read.tested..read.line).cover?(c.line)}
      options=candidates & local.flat_map(&:reached).to_set
      text={read.path=>texts.fetch(read.path)}
      file_calls=calls.select{|c|c.path==read.path}
      present=->(xs){ChangedReads.of(text,file_calls,pure,pure|xs).any?{|r|r.line==read.line && r.column==read.column}}
      next [read.line,"outside slice"] if present.call(options)
      needed=options.dup
      options.sort.each{|id|needed.delete(id) unless present.call(needed-[id])}
      [read.path,read.line,needed.to_a.sort]
    end
    p audit
    selected=audit.flat_map(&:last).to_set
    raise unless run.call(selected)==after
    p selected.sort
  end
  p [app,candidates.size,base.size,after.size,(base-after).map{|r|[r.owner,r.name,r.change]}]
end
