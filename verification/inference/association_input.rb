# frozen_string_literal: true
require_relative "aligned_exit"

module AssociationInput
  module_function
  def calls(src)
    tree = Prism.parse(src)
    raise "syntax" unless tree.success?
    queue = [tree.value]
    queue.each { queue.concat(_1.compact_child_nodes) }
    queue.grep(Prism::CallNode)
  end

  def collect(texts,selector,association,keyword,helper,controller)
    rows = []
    texts.each do |path,text|
      next unless text.include?(selector)
      return unless path.end_with?(".rb")
      calls(text).each do |send|
        next unless send.name.to_s==selector
        assoc = send.receiver
        unless Prism::CallNode === assoc && assoc.name.to_s==association
          args = send.arguments&.arguments.to_a
          return if args.any? { |a| Prism::ForwardingArgumentsNode === a || Prism::SplatNode === a || (Prism::KeywordHashNode === a && a.elements.any? { |p| !(Prism::AssocNode === p) || !(Prism::SymbolNode === p.key) || p.key.unescaped==keyword }) }
          next # Other selectors without the required keyword cannot enter the body.
        end
        return unless !assoc.block && !assoc.arguments && !assoc.safe_navigation? && !send.block && send.arguments&.arguments&.size==1
        kwargs = send.arguments.arguments.first
        return unless Prism::KeywordHashNode === kwargs && kwargs.elements.size==1
        arg = kwargs.elements.first
        return unless Prism::AssocNode === arg && Prism::SymbolNode === arg.key && arg.key.unescaped==keyword
        value = arg.value
        if Prism::StringNode === value
          rule = "literal"
        elsif path==controller && Prism::CallNode === value && !value.receiver && !value.arguments && !value.block && value.name.to_s==helper
          rule = "paired helper"
        else
          return
        end
        rows << {path:,line:send.location.start_line,site:send.location.start_offset,receiver:assoc.receiver&.slice,
          input:[value.location.start_offset,value.location.end_offset,helper],rule:}
      end
    end
    rows unless rows.empty?
  end

  def callback(text,ivar)
    tree = Prism.parse(text)
    return unless tree.success?
    mod = tree.value.statements.body.first
    return unless Prism::ModuleNode === mod && Prism::StatementsNode === mod.body
    hooks = mod.body.body.grep(Prism::CallNode).select { _1.name==:included && Prism::BlockNode === _1.block }
    return unless hooks.size==1 && hooks.first.block.body&.body&.size==1
    hook = hooks.first.block.body.body.first
    return unless Prism::CallNode === hook && !hook.receiver && hook.name==:before_action && !hook.block && hook.arguments&.arguments&.size==1
    sym = hook.arguments.arguments.first
    return unless Prism::SymbolNode === sym
    fn = mod.body.body.grep(Prism::DefNode).find { _1.name.to_s==sym.unescaped && !_1.receiver }
    return unless fn && Prism::StatementsNode === fn.body && fn.body.body.size==1
    write = fn.body.body.first
    return unless Prism::InstanceVariableWriteNode === write && write.name.to_s==ivar
    call = write.value
    return unless Prism::CallNode === call && call.name==:find && !call.block && !call.safe_navigation?
    scope = call.receiver
    return unless Prism::CallNode === scope && scope.receiver && !scope.arguments && !scope.block
    [mod.constant_path.slice,fn.name.to_s,scope.receiver.slice]
  end
end

if $PROGRAM_NAME==__FILE__
  app,root,ledger,aligned,controller,concern,association,selector,keyword,helper,out = ARGV
  data = JSON.parse(File.read(ledger))
  texts = data.fetch("sources").to_h do |path,sha|
    s = File.read(File.join(app,path))
    raise path unless Digest::SHA256.hexdigest(s)==sha
    [path,s]
  end
  rows = AssociationInput.collect(texts,selector,association,keyword,helper,controller) or raise "open"
  sites = rows.select { _1[:rule]=="paired helper" }
  raise unless sites.size==1 && sites.first[:receiver]&.start_with?("@")
  src = texts.fetch(controller)
  owner = Prism.parse(src).value.statements.body.first.constant_path.slice
  mod,hook,model = AssociationInput.callback(texts.fetch(concern),sites.first[:receiver])
  raise unless model && src.lines.any? { _1.strip=="include "+mod }
  raise if src.match?(/#{Regexp.escape(sites.first[:receiver])}\s*=(?!=)/)
  row = JSON.parse(File.read(aligned)).find { _1["path"]==controller } or raise
  raise unless row["sha"]==data["sources"][controller]
  pair = AlignedExit.index(row["pairs"])[sites.first[:input]]
  raise unless pair==["::#{owner}##{helper}","::String"]
  dir = File.join(root,"sig/sigfactory")
  contracts = AlignedExit.contracts(dir)
  assoc_key = [model,"instance",association]
  proxy = contracts.fetch(assoc_key)[:types].uniq
  raise unless proxy.size==1 && proxy.first.end_with?("::ActiveRecord_Associations_CollectionProxy")
  target = proxy.first.delete_prefix("::").delete_suffix("::ActiveRecord_Associations_CollectionProxy")
  rel = target.gsub("::","/").gsub(/([a-z\d])([A-Z])/,'\1_\2').downcase+".rbs"
  sig = File.read(File.join(dir,rel))
  raise unless sig.split("class "+proxy.first+" < ",2).fetch(1).include?("forwards_to: ::#{target}.#{selector}")
  key = [target,"singleton",selector]
  raise if data["evidence"].any? { _1["key"]==key }
  old = sig.lines.map(&:chomp).find { _1.start_with?("  def self.#{selector}: (#{keyword}: untyped)") } or raise
  fresh = old.sub("#{keyword}: untyped","#{keyword}: ::String")
  deps = [[mod,"instance",hook],assoc_key,[owner,"instance",helper]]
  raise unless deps.all? { contracts.key?(_1) }
  raise if File.exist?(out)
  FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
  File.write(File.join(out,rel),sig.sub(old,fresh))
  data["evidence"] << {key:,boot:data["boot"],before:old,after:fresh,origin:{rows:,controller:,concern:,proxy:,edges:deps.map { |k| {dispatch:k,contract:contracts[k]} },
    assumes:"closed association and test fixture calls, no additional direct, delegated, dynamic or external entries; ordinary callback ordering, lookup and no intervening mutation. Array alternative has no such association, so it cannot enter the target. Recompute on inventory or boot change."}}
  File.write(out+".json",JSON.generate(data))
  p [fresh,rows.size]
end
