# frozen_string_literal: true
require_relative "factory_fallback"

module NormalReflection
  module_function
  def filter(models,association,target,omitted:)
    return unless omitted && models.any? && models.map { _1.fetch("name") }.uniq.size==models.size
    rows = models.map do |model|
      matches = model.fetch("associations").select { _1.fetch("name")==association }
      return if matches.size>1 || matches.any? { _1["held"] || !_1["model"] }
      [model.fetch("name"),matches.first]
    end
    surviving = rows.select { |_,a| a && a["model"]==target }.map(&:first)
    return if surviving.empty?
    {rows:,surviving:,association:,target:,omitted:,
      assumes:"Closed complete reflection universe and ordinary inherited reflection. A missing or mismatched reflection returns nil. NilClass lacks the required next method. No alternate dispatch, explicit value or continuation after failure."}
  end

  def dominates(fn,sink,selector)
    return unless Prism::StatementsNode === fn.body
    arg = fn.parameters.requireds.first.name
    kw = fn.parameters.keywords
    return unless kw.one? && Prism::OptionalKeywordParameterNode === kw.first && Prism::NilNode === kw.first.value
    name = kw.first.name
    guard = fn.body.body[1]
    return unless Prism::IfNode === guard && guard.predicate.slice=="#{name}.nil?" && !guard.subsequent
    return unless guard.statements.slice=="#{name} = #{arg}.#{selector}(#{fn.parameters.requireds.fetch(1).name}).content.to_s"
    nodes = [fn.body]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? { |x| %i[begin_node rescue_modifier_node block_node lambda_node].include?(x.type) ||
      (x.respond_to?(:name) && x.type.to_s.start_with?("local_variable") &&
       !x.is_a?(Prism::LocalVariableReadNode) && [arg,name,fn.parameters.requireds.last.name].include?(x.name) &&
       x!=guard.statements.body.first) }
    hits = nodes.grep(Prism::CallNode).select { _1.name==sink }
    return unless hits.one? && hits.first.slice=="#{sink}(#{arg})" && hits.first.location.start_offset>guard.location.end_offset
    [guard.location.start_offset,hits.first.location.start_offset]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,boot,helper,name,sink,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(input))
  raise unless data["boot"]==Digest::SHA256.file(boot).hexdigest
  facts = JSON.parse(File.read(boot))
  entries = data.fetch("evidence")
  bridge = entries.find { _1["key"].last==name && _1.dig("origin","proof","sym") }.fetch("origin").fetch("proof")
  row = entries.find { _1["key"].last==name && _1.dig("origin","row") }
  owner = row["key"].first
  path = row.dig("origin","row","path")
  selector = bridge.dig("input","selector")
  raise unless row.dig("origin","row","sites").map { _1["path"] }==[bridge["path"]]
  files = Dir.glob("{app,test,lib,db,config}/**/*",base:app).sort.select { File.file?(File.join(app,_1)) }
  paths = files.grep(/\.(rb|erb|haml|slim|builder|jbuilder|rake)$/)
  raise unless paths==data["factory_scan"].keys
  texts = paths.to_h do |p|
    s = File.read(File.join(app,p))
    raise unless Digest::SHA256.hexdigest(s)==data["factory_scan"][p]
    [p,s]
  end
  raise unless texts.fetch(path).scan(/\b#{sink}\b/).size==2
  isolated = []
  texts.each do |p,s|
    next if p==path || !s.match?(/\b#{sink}\b/)
    raise p unless p.start_with?("test/") && s.scan(/def #{sink}\(/).one?
    isolated << p
  end
  find = lambda do |p,m|
    tree = Prism.parse(texts.fetch(p))
    raise unless tree.success?
    tree.value.breadth_first_search { |x| Prism::DefNode === x && x.name.to_s==m && !x.receiver } or raise
  end
  reflection = find.call(helper,selector)
  match = reflection.body.slice.match(/\Aif self\.class\.reflect_on_association\("(\w+)#\{(\w+)\}"\)&\.klass == ([\w:]+)\s+public_send\(\2\)\s+end\z/) or raise
  raise unless reflection.parameters.requireds.first.name.to_s==match[2]
  source = find.call(path,name)
  offsets = NormalReflection.dominates(source,sink.to_sym,selector) or raise
  kw = source.parameters.keywords.first.name.to_s
  omitted = !row["origin"]["keys"].include?(kw) && row["after"].include?("?#{kw}: nil")
  proof = NormalReflection.filter(facts.fetch("models"),match[1]+bridge.fetch("sym"),match[3],omitted:) or raise
  target = find.call(path,sink)
  arg = target.parameters.requireds.first.name
  exit_call = target.body.body.first
  raise unless target.body.body.one? && Prism::CallNode === exit_call && exit_call.name==:to_s &&
    !exit_call.arguments && !exit_call.block && Prism::CallNode === exit_call.receiver &&
    exit_call.receiver.name==:to_signed_global_id && exit_call.receiver.receiver.slice==arg.to_s
  key = [owner,"instance",sink]
  raise if entries.any? { _1["key"]==key }
  file = owner.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
  sig = File.read(File.join(root,file))
  raise unless sig.lines.map(&:chomp).include?(row["after"])
  before = sig.lines.map(&:chomp).grep(/^  def #{sink}: \(untyped #{arg}\).* -> untyped$/).fetch(0)
  type = proof[:surviving].map { "::"+_1 }.join(" | ")
  after = before.sub("untyped #{arg}","(#{type}) #{arg}").delete_suffix("untyped")+"::String"
  sig = sig.sub(before){ after }
  RBS::Parser.parse_signature(sig)
  FileUtils.mkdir_p(File.dirname(File.join(out,file)))
  File.write(File.join(out,file),sig)
  entries << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,"verified"=>false,
    "origin"=>{path:,helper:,bridge:,offsets:,proof:,isolated:,dependency:row["key"],
      assumes:"Standard form builder and signed global id string conversion, no alternative callers or test mixing. Revoke on explicit value, non-model input overriding reflection, dispatch, template, test isolation or boot change. Earlier wrapper still nullable."}}
  File.write(out+".json",JSON.generate(data))
  puts after
end
