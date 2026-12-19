# frozen_string_literal: true
require_relative "memo_scope"
module CallbackNode
  module_function
  NODE = "::Nokogiri::XML::Node"
  ATTRS = "::Array[::Nokogiri::XML::Attr]"
  API = <<~RBS
    module ::Nokogiri
    end
    module ::Nokogiri::XML
    end
    class ::Nokogiri::XML::Node
      def name: () -> ::String
      def element?: () -> bool
      def []: (::String) -> ::String?
      def attribute_nodes: () -> ::Array[::Nokogiri::XML::Attr]
      def remove_attribute: (::String) -> ::Nokogiri::XML::Attr?
    end
    class ::Nokogiri::XML::Attr < ::Nokogiri::XML::Node
      def value: () -> ::String?
      def remove: () -> self
    end
  RBS
  def array_exit(fn,param)
    return unless Prism::StatementsNode === fn.body && fn.body.body.one?
    call = fn.body.body.first
    return unless Prism::CallNode === call && call.name==:each && !call.arguments && !call.safe_navigation? && Prism::BlockNode === call.block
    recv = call.receiver
    return unless Prism::CallNode === recv && recv.name==:attribute_nodes && !recv.arguments && !recv.block && !recv.safe_navigation?
    return unless Prism::LocalVariableReadNode === recv.receiver && recv.receiver.name==param
    return if call.block.breadth_first_search { |n| %i[break_node return_node yield_node rescue_node].include?(n.type) }
    ATTRS
  end
  def derive(cls,texts)
    methods = cls.body.body.grep(Prism::DefNode).reject(&:receiver)
    inputs = {}
    methods.each do |fn|
      next unless %i[scrub keep_node? scrub_attributes].include?(fn.name)
      next unless fn.parameters&.compact_child_nodes&.size==1 && fn.parameters.requireds.first
      inputs[fn.name] = {param:fn.parameters.requireds.first.name,via:"PermitScrubber callback"}
    end
    methods.each do |fn|
      next unless inputs[fn.name] && Prism::StatementsNode === fn.body && fn.body.body.one?
      tap = fn.body.body.first
      next unless Prism::CallNode === tap && tap.name==:tap && Prism::ForwardingSuperNode === tap.receiver
      next unless Prism::BlockNode === tap.block && !tap.block.parameters && tap.block.body&.body&.one?
      guard = tap.block.body.body.first
      next unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one?
      pred = guard.predicate
      param = inputs[fn.name][:param]
      next unless Prism::CallNode === pred && pred.name==:element? && !pred.arguments && !pred.block &&
        Prism::LocalVariableReadNode === pred.receiver && pred.receiver.name==param
      send = guard.statements.body.first
      next unless Prism::CallNode === send && !send.receiver && !send.block && send.arguments&.arguments&.one?
      arg = send.arguments.arguments.first
      next unless Prism::LocalVariableReadNode === arg && arg.name==param
      target = methods.find { _1.name==send.name }
      next unless target && target.parameters&.requireds&.size==1 && target.parameters.compact_child_nodes.one?
      next unless texts.sum { _1.scan(/\b#{Regexp.escape(send.name)}\b/).length }==2
      inputs[send.name] = {param:target.parameters.requireds.first.name,via:fn.name,site:send.location.start_offset}
    end
    inputs
  end
end
if $PROGRAM_NAME==__FILE__
  root,app,ledger,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  lock = File.read(File.join(app,"Gemfile.lock"))
  versions = %w[rails-html-sanitizer loofah nokogiri].zip(%w[1.7.2 2.25.3 1.19.5]).to_h
  versions.each { |gem,v| raise gem unless lock.include?("    #{gem} (#{v})") }
  raise if File.exist?(out)
  FileUtils.mkdir_p(out)
  texts.each do |path,src|
    next unless path.start_with?("app/models/") && path.end_with?(".rb")
    rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
    file = File.join(root,"sig/sigfactory",rel)
    next unless File.file?(file)
    sig = File.read(file)
    owner = sig[/^class ::([\w:]+) < ::Rails::HTML::PermitScrubber$/,1] or next
    tree = Prism.parse(src)
    raise path unless tree.success?
    cls = tree.value.statements.body.find { |n| Prism::ClassNode === n && n.constant_path.slice==owner } or next
    CallbackNode.derive(cls,texts.values).each do |name,proof|
      old = sig[/^  (?:private )?def #{Regexp.escape(name)}: \(untyped #{proof[:param]}\) .*$/] or next
      next if proof[:site] && !old.include?("private def")
      key = [owner,"instance",name.to_s]
      next if data["evidence"].any? { _1["key"]==key }
      fresh = old.sub("(untyped ","("+CallbackNode::NODE+" ")
      fn = cls.body.body.grep(Prism::DefNode).find { _1.name==name && !_1.receiver }
      if (result = CallbackNode.array_exit(fn,proof[:param])) && fresh.end_with?("-> untyped")
        fresh = fresh.sub(/untyped$/,result)
        proof[:exit] = "standard Array#each returns receiver; no early exit"
      end
      sig = sig.sub(old,fresh)

      edges = proof[:site] ? [{dispatch:[owner,"instance",proof[:via].to_s]}] : []
      data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{path:,proof:,versions:,edges:,
        api:Digest::SHA256.hexdigest(CallbackNode::API),assumes:"only standard DOM traversal or indicated forwarding; no external manual calls, dynamic redefinition or reflection; withdraw on caller, version, boot or source change"}}
      p key
    end
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
    File.write(File.join(out,"node_contract.rbs"),CallbackNode::API)
  end
  File.write(out+".json",JSON.generate(data))
end
