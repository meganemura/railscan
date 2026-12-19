# frozen_string_literal: true
require_relative "short_exits"
require "rbs"
require_relative "rescue_sentence"
require "fileutils"

module FactoryFallback
  module_function
  def pattern(fn)
    p = fn.parameters
    return unless p && p.compact_child_nodes.one? && p.optionals.one? && Prism::NilNode === p.optionals.first.value
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    call = fn.body.body.first
    return unless Prism::CallNode === call && call.name == :new && !call.receiver && !call.block
    args = call.arguments&.arguments
    return unless args&.size == 2 && Prism::SymbolNode === args.first
    expr = args.last
    name = p.optionals.first.name
    name if Prism::OrNode === expr && Prism::LocalVariableReadNode === expr.left &&
      expr.left.name == name && Prism::StringNode === expr.right
  end

  def domain(call)
    return if call.block
    args = call.arguments&.arguments || []
    return "nil" if args.empty?
    return unless args.one?
    case args.first
    when Prism::NilNode then "nil"
    when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
    end
  end
end

if $PROGRAM_NAME == __FILE__
  app,root,input,a,b,out,*api = ARGV
  contracts = RescueSentence.contracts(api) unless api.empty?
  raise if File.exist?(out)
  indexes = [a,b].map { ShortExits.index(_1) }
  d = JSON.parse(File.read(input))
  files = Dir.glob("{app,test,lib,db,config}/**/*",base:app).sort.select { File.file?(File.join(app,_1)) }
  files = files.grep(/\.(rb|erb|haml|slim|builder|jbuilder|rake)$/).to_h { [_1,File.read(File.join(app,_1))] }
  hashes = files.transform_values { Digest::SHA256.hexdigest(_1) }
  raise unless d["sources"].all? { |k,h| hashes[k]==h }
  calls = Hash.new { |h,k| h[k]=[] }
  defs = []
  files.each do |path,s|
    next unless path.end_with?(".rb")
    tree = Prism.parse(s)
    raise path unless tree.success?
    nodes = [tree.value]
    nodes.each do |node|
      nodes.concat(node.compact_child_nodes)
      calls[node.name] << [path,node,tree.value] if Prism::CallNode === node
    end
    next unless path.start_with?("app/models/")
    tree.value.statements.body.grep(Prism::ClassNode).each do |cls|
      next unless Prism::StatementsNode === cls.body
      cls.body.body.grep(Prism::SingletonClassNode).each do |sc|
        next unless Prism::SelfNode === sc.expression && Prism::StatementsNode === sc.body
        sc.body.body.grep(Prism::DefNode).each do |fn|
          next if fn.receiver
          param = FactoryFallback.pattern(fn)
          defs << [path,cls.constant_path.slice,fn,param] if param
        end
      end
    end
  end
  defs.group_by(&:first).each do |path,rows|
    file = path.delete_prefix("app/models/").delete_suffix(".rb")+".rbs"
    original = sig = File.read(File.join(root,file))
    rows.each do |_,owner,fn,param|
      name = fn.name
      next unless sig.lines[1].split[1]=="::"+owner
      next if files.any? { |p,s| !p.end_with?(".rb") && s.match?(/\b#{name}\b/) }
      key = [owner,"singleton",name.to_s]
      next if d["evidence"].any? { _1["key"]==key }
      sites = calls[name].map do |p,node,tree|
        witness = ShortExits.witness(node,p,indexes)
        type = FactoryFallback.domain(node)
        proof = RescueSentence.derive(node,tree) if contracts && !type
        type = "::String" if proof
        next unless type && witness && witness[:call]["method_decls"]==["::#{owner}.#{name}"] &&
          witness[:call]["receiver_type"]=="singleton(::#{owner})"
        contracts ? [p,witness,proof,type] : [p,witness,type]
      end
      next if sites.empty? || sites.include?(nil)
      type = sites.any? { _1.last=="::String" } ? "::String?" : "nil"
      before = sig.lines.map(&:chomp).grep(/^  def self\.#{name}: \(\?untyped #{param}\)/).first or next
      after = before.sub("?untyped ","?#{type} ")
      sig = sig.sub(before){ after }
      puts after
      d["evidence"] << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,
        "origin"=>{path:,sites:,offset:fn.location.start_offset,default:"nil",fallback:"::String",
          assumes:"Only indexed direct callers, stable singleton dispatch, no reflective, callback or external entries. Omission-only nil is a closed-program observation. Revoke on caller set, boot, dispatch or source change."}}
    end
    next if sig==original
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,file)))
    File.write(File.join(out,file),sig)
  end
  raise if d["factory_scan"] && d["factory_scan"]!=hashes
  d["sentence_api"] = contracts if contracts
  d["factory_scan"] = hashes
  File.write(out+".json",JSON.generate(d))
end
