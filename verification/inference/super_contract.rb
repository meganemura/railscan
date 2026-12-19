# frozen_string_literal: true
require_relative "factory_fallback"

module SuperContract
  module_function
  def branch(fn)
    return unless Prism::StatementsNode === fn.body && fn.parameters&.requireds&.one? && fn.parameters.compact_child_nodes.one?
    body = fn.body.body
    return if fn.body.breadth_first_search { |x| %i[break_node next_node redo_node lambda_node rescue_node ensure_node throw_node].include?(x.type) }
    if body.size==2 && Prism::ForwardingSuperNode === body.last && !body.last.block
      guard = body.first
      return unless Prism::IfNode === guard && !guard.subsequent && guard.statements.slice=="return false"
      return if guard.predicate.breadth_first_search { |x| Prism::ReturnNode === x }
      return [:early_false,"bool"]
    end
    n = body.first
    return unless body.one? && Prism::IfNode === n && Prism::ElseNode === n.subsequent && n.subsequent.statements.slice=="super"
    return if n.breadth_first_search { |x| Prism::ReturnNode === x }
    last = n.statements.body.last
    return unless Prism::CallNode === last && !last.safe_navigation?
    if Prism::ConstantReadNode === last.receiver && !last.block
      type = yield(last.receiver.name,last.name)
      return [:predicate,type] if type=="bool"
    elsif last.name==:each && Prism::BlockNode === last.block && !last.arguments &&
        last.receiver&.slice=="#{fn.parameters.requireds.first.name}.attribute_nodes"
      return if n.statements.breadth_first_search { |x| x.respond_to?(:name) && x.name==fn.parameters.requireds.first.name &&
        x.type.to_s.start_with?("local_variable") && !x.is_a?(Prism::LocalVariableReadNode) }
      return [:each,"::Array[::Nokogiri::XML::Attr]"]
    end
    nil
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,input,boot,parent,css,out = ARGV
  raise if File.exist?(out)
  hashes = [parent,css].map { Digest::SHA256.file(_1).hexdigest }
  raise unless hashes==%w[c072ce989ec18761dfb0f0b45efd92637469a8d60ede9a817faae1713571cd43 f7088eac7480b599f032de83c8090cfbfa342dbc045b7c4f83deacd813914b46]
  d = JSON.parse(File.read(input))
  raise unless d["boot"]==Digest::SHA256.file(boot).hexdigest
  lock = File.read(File.join(app,"Gemfile.lock"))
  raise unless lock.include?("rails-html-sanitizer (1.7.2)") && lock.include?("loofah (2.25.3)")
  rows = d["evidence"]
  JSON.parse(File.read(boot))["namespaces"].each do |ns|
    next unless ns["superclass"]=="Rails::HTML::PermitScrubber"
    owner = ns["name"]
    rel = owner.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase
    path = "app/models/#{rel}.rb"
    src = File.read(File.join(app,path))
    raise unless d["factory_scan"][path]==Digest::SHA256.hexdigest(src)
    cls = Prism.parse(src).value.statements.body.first
    init = cls.body.body.grep(Prism::DefNode).find { _1.name==:initialize }
    raise unless init.body.body.first.slice=="super" && init.body.body.drop(1).map(&:name)==[:tags=,:attributes=]
    file = rel+".rbs"
    sig = File.read(File.join(root,file))
    cls.body.body.grep(Prism::DefNode).each do |fn|
      rule = {scrub_attribute?:[:early_false,"bool",91],keep_node?:[:predicate,"bool",95],
        scrub_attributes:[:each,"::String | nil",112]}[fn.name] or next
      dep = nil
      kind,result = SuperContract.branch(fn) do |constant,method|
        dep = rows.find { _1["key"]==[constant.to_s,"singleton",method.to_s] }
        "bool" if dep && dep["after"].end_with?(" -> bool")
      end
      next unless kind==rule.first
      key = [owner,"instance",fn.name.to_s]
      prior = rows.find { _1["key"]==key }
      before = sig.lines.map(&:chomp).grep(/^  def #{Regexp.escape(fn.name.to_s)}: .* -> untyped$/).fetch(0)
      raise if prior && !before.end_with?(prior["after"])
      after = before.delete_suffix("untyped")+(result==rule[1] ? result : "(#{result} | #{rule[1]})")
      if kind==:early_false
        raise unless d["factory_scan"].keys.grep(/\.(rb|erb)$/).all? { |p| File.read(File.join(app,p)).scan(fn.name.to_s).size==(p==path ? 1 : 0) }
        after = after.sub("(untyped ","(::String ")
      end
      sig = sig.sub(before){ after }
      rows.delete(prior)
      rows << {"key"=>key,"boot"=>d["boot"],"before"=>before,"after"=>after,"verified"=>false,
        "origin"=>{path:,prior:,hashes:,lock:Digest::SHA256.hexdigest(lock),rule:,offset:fn.location.start_offset,
          dependency:dep&.fetch("key"),assumes:"Only standard DOM visitor calling attribute predicate on Attr#name. Stable non-nil tag and attribute sets after construction. Native each returns receiver and CSS serialization returns String. Revoke on writer, visitor, parent, dispatch, dependency or gem change."}}
      puts after
    end
    RBS::Parser.parse_signature(sig)
    FileUtils.mkdir_p(File.dirname(File.join(out,file)))
    File.write(File.join(out,file),sig)
  end
  File.write(out+".json",JSON.generate(d))
end
