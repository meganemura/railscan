# frozen_string_literal: true
require_relative "factory_fallback"
require_relative "exception_inputs"

module FallbackStorage
  module_function
  def route(cls,inputs)
    edges = ExceptionInputs.derive(cls) or return
    factories = cls.body.body.grep(Prism::SingletonClassNode).flat_map { _1.body.body.grep(Prism::DefNode) }
    return unless edges[:edges].all? do |edge|
      defs = factories.select { _1.name==edge[:name] }
      next false unless defs.one?
      p = FactoryFallback.pattern(defs.first)
      p && ["?nil #{p}","?::String? #{p}"].include?(inputs[edge[:name].to_s])
    end
    init = cls.body.body.grep(Prism::DefNode).find { _1.name==:initialize && !_1.receiver }
    p = init.parameters
    return unless p.compact_child_nodes.size==2 && p.optionals.one? && Prism::NilNode === p.optionals.first.value
    n = p.optionals.first.name
    write = init.body.body[1]
    return unless Prism::InstanceVariableWriteNode === write && Prism::LocalVariableReadNode === write.value && write.value.name==n
    reader = write.name.to_s.delete_prefix("@")
    return unless cls.body.body.grep(Prism::CallNode).one? { |c| c.name==:attr_reader && !c.receiver &&
      c.arguments&.arguments&.any? { Prism::SymbolNode === _1 && _1.unescaped==reader } }
    return if cls.breadth_first_search { |x| x!=write && x.respond_to?(:name) && x.name==write.name &&
      !x.is_a?(Prism::InstanceVariableReadNode) }
    {reader:,input:n,write:write.location.start_offset,edges:,inputs:,
      assumes:"Recheck all factory domains, constructor closure and sole write. String on observed new edges, keep nil for default and possible pre-init reads. No reopen, reflective writes, reader replacement or alternate constructors."}
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,out = ARGV
  raise if File.exist?(out)
  d = JSON.parse(File.read(input))
  d.fetch("factory_scan").each { |p,h| raise unless Digest::SHA256.file(File.join(app,p)).hexdigest==h }
  rows = d["evidence"]
  rows.dup.each do |prior|
    owner,kind,name = prior["key"]
    next unless kind=="instance" && name=="initialize" && prior.dig("origin","fields","edges")
    path = prior["origin"]["path"]
    cls = Prism.parse_file(File.join(app,path)).value.statements.body.grep(Prism::ClassNode).find { _1.constant_path.slice==owner }
    next unless cls
    file = path.delete_prefix("app/models/").delete_suffix(".rb")+".rbs"
    sig = File.read(File.join(root,file))
    inputs = rows.select { _1["key"].take(2)==[owner,"singleton"] && _1.dig("origin","fallback")=="::String" }.to_h do |r|
      raise unless sig.lines.map(&:chomp).include?(r["after"])
      [r["key"].last,r["after"][/\(([^)]+)\)/,1]]
    end
    route = FallbackStorage.route(cls,inputs) or next
    raise unless prior.dig("origin","fields","edges")==JSON.parse(JSON.generate(route[:edges][:edges]))
    reader = route[:reader]
    next if rows.any? { _1["key"]==[owner,kind,reader] }
    rows.delete(prior)
    [name,reader].each do |method|
      before = sig.lines.map(&:chomp).grep(/^  def #{method}: /).fetch(0)
      if method==name
        raise unless before.end_with?(prior["after"])
        after = before.sub("?untyped #{route[:input]}","?::String? #{route[:input]}")
      else
        raise unless before.end_with?(" -> untyped")
        after = before.delete_suffix("untyped")+"::String?"
      end
      raise if before==after
      puts after
      sig = sig.sub(before){ after }
      rows << {"key"=>[owner,kind,method],"boot"=>d["boot"],"before"=>before,"after"=>after,
        "verified"=>false,"origin"=>{path:,prior:,route:route.merge(dependencies:inputs.keys.map { [owner,"singleton",_1] })}}
    end
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,file)))
    File.write(File.join(out,file),sig)
  end
  File.write(out+".json",JSON.generate(d))
end
