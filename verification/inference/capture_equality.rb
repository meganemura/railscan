# frozen_string_literal: true
require_relative "aligned_exit"
module CaptureEquality
  module_function
  def result(fn,owner,c,models)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    n = fn.body.body.first
    return unless Prism::CallNode === n && !n.safe_navigation? && !n.block && n.arguments
    x = n.receiver
    return unless Prism::CallNode === x && !x.block && !x.arguments && !x.safe_navigation?
    return if fn.body.breadth_first_search { %i[return_node block_node yield_node].include?(_1.type) }
    args = n.arguments.arguments
    if n.name==:[] && x.name==:to_s && args.size==2 && Prism::RegularExpressionNode === args[0] &&
        Prism::IntegerNode === args[1]
      return ["::String?",:capture]
    end
    return unless n.name==:== && Prism::SelfNode === x.receiver && args.one? && Prism::LocalVariableReadNode === args.first
    deps = ["","::_Record","::_Unsaved"].filter_map { c[[owner+_1,"instance",x.name.to_s]] }
    return if deps.empty?
    types = deps.flat_map { _1[:types] }.map { _1.delete_suffix(" | nil").delete_suffix("?") }.uniq
    return unless types.one? && models.include?(types.first)
    ["bool",:model_equality,deps]
  end
end
if $PROGRAM_NAME==__FILE__
  app,root,ledger,boot,out = ARGV
  raise if File.exist?(out)
  data = JSON.parse(File.read(ledger))
  raise unless data["boot"]==Digest::SHA256.file(boot).hexdigest
  models = JSON.parse(File.read(boot))["namespaces"].filter_map do |ns|
    "::"+ns["name"] if ns["superclass"]=="ApplicationRecord" && !ns["defined_methods"].any? { _1["name"]=="==" }
  end
  c = AlignedExit.contracts(root)
  data["sources"].each do |path,sha|
    next unless path.start_with?("app/") && path.end_with?(".rb")
    src = File.read(File.join(app,path))
    next unless src.include?(".to_s[") || src.include?(" == ")
    raise unless Digest::SHA256.hexdigest(src)==sha
    tree = Prism.parse(src)
    next unless tree.success?
    scopes = tree.value.statements.body.select { Prism::ClassNode === _1 || Prism::ModuleNode === _1 }
    next unless scopes.one? && Prism::StatementsNode === scopes.first.body
    owner = scopes.first.constant_path.slice
    rel = path.sub(%r{\Aapp/\w+/(?:concerns/)?},"").delete_suffix(".rb")+".rbs"
    next unless File.file?(File.join(root,rel))
    original = sig = File.read(File.join(root,rel))
    next unless sig.lines[1].split[1]=="::"+owner
    scopes.first.body.body.grep(Prism::DefNode).reject(&:receiver).each do |fn|
      proof = CaptureEquality.result(fn,owner,c,models) or next
      key = [owner,"instance",fn.name.to_s]
      next unless c.dig(key,:types)==["untyped"] && !data["evidence"].any? { _1["key"]==key }
      before = sig.lines.take_while { _1.chomp!="end" }.map(&:chomp).grep(/^  (private )?def #{Regexp.escape(fn.name.to_s)}: .* -> untyped$/).first or next
      after = before.delete_suffix("untyped")+proof.first
      puts [owner,after].inspect
      sig = sig.sub(before) { after }
      data["evidence"] << {"key"=>key,"boot"=>data["boot"],"before"=>before,"after"=>after,
        "origin"=>{path:,sha:,proof:,offset:fn.location.start_offset,
          assumes:"Standard to_s and String regexp capture returns String or nil. Ordinary nil/ActiveRecord equality with standard scalar IDs and no custom equality. Withdraw on source, association, primary key or dispatch change."}}
    end
    next if sig==original
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
