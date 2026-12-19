# frozen_string_literal: true
require_relative "record_reuse"

module ReuseBinding
  module_function
  # Validate a boot edge separately from the enclosing lexical class.
  # The block can have a different self, for example under instance_exec.
  def context(owner,path,source,call,fact)
    return unless fact && fact[:owner] == owner && fact[:source] == Digest::SHA256.hexdigest(source)
    return unless fact[:offset] == call.location.start_offset && fact[:name] == call.name &&
      fact[:complete] == true && fact[:dependencies]&.any?
    return unless Prism::BlockNode === call.block && !call.block.breadth_first_search { |n| Prism::DefNode === n }
    {key:[owner,:instance,call.name],fn:call.block,path:,digest:fact[:source],context:fact}
  end

  def calls(row)
    queue = [row[:fn].body].compact
    queue.each do |node|
      next if %i[def_node class_node module_node block_node lambda_node singleton_class_node].include?(node.type)
      queue.concat(node.compact_child_nodes)
    end
    queue.grep(Prism::CallNode).select do |node|
      Prism::ConstantReadNode === node.receiver && !node.block && !node.safe_navigation? &&
        node.arguments&.arguments&.any? && node.arguments.arguments.none? { %i[splat_node forwarding_arguments_node].include?(_1.type) }
    end
  end

  def owner_path(wrapper,field)
    fn = wrapper[:fn]
    return unless Prism::StatementsNode === fn.body && fn.parameters
    args = fn.parameters.requireds
    return unless args.all? { Prism::RequiredParameterNode === _1 } && args == fn.parameters.compact_child_nodes
    call = fn.body.body.last
    return unless Prism::CallNode === call && call.arguments&.arguments&.one?
    hash = call.arguments.arguments.first
    return unless Prism::KeywordHashNode === hash || Prism::HashNode === hash
    pair = hash.elements.find { |p| Prism::AssocNode === p && Prism::SymbolNode === p.key && p.key.unescaped.to_sym == field }
    return unless pair
    value = pair.value
    if Prism::CallNode === value
      return if value.arguments || value.block || value.safe_navigation?
      member = value.name
      value = value.receiver
    end
    return unless Prism::LocalVariableReadNode === value && value.depth.zero?
    slot = args.index { _1.name == value.name }
    return unless slot && args.count { _1.name == value.name } == 1
    return if fn.body.breadth_first_search do |n|
      n.type.to_s.start_with?("local_variable_") && n.respond_to?(:name) &&
        n.name == value.name && !n.is_a?(Prism::LocalVariableReadNode)
    end
    [slot,member]
  end

  def lookup(relations,owner,reader,kind)
    edge = relations[[owner,reader]]
    edge if edge && edge[:kind] == kind && edge[:complete] == true && edge[:dependencies]&.any?
  end

  def derive(caller,wrapper,call,summary,relations,dispatch,field:nil)
    return unless caller[:key][1] == :instance && calls(caller).include?(call)
    return unless wrapper[:key] == [call.receiver.name.to_s,:singleton,call.name]
    slot,reader = owner_path(wrapper,summary[:field])
    return unless slot
    value = call.arguments.arguments[slot]
    model = caller[:key].first
    links = []
    if Prism::CallNode === value && !value.receiver && !value.arguments && !value.block
      input = lookup(relations,model,value.name,:belongs_to) or return
      links << input
      model = input[:target]
    elsif Prism::InstanceVariableReadNode === value && field && field[:field] == value.name
      return unless field[:assumption][:entry] == caller[:key] && field[:assumption][:digest] == caller[:digest]
      links << field
      model = field[:type]
    elsif !value.is_a?(Prism::SelfNode)
      return
    end
    actual = model
    if reader
      relation = lookup(relations,model,reader,:belongs_to) or return
      links << relation
      model = relation[:target]
    end
    many = lookup(relations,model,summary[:association],:has_many) or return
    links << many
    site = NormalTailGraph.site(caller,call)
    matched = dispatch[site]
    return unless matched && matched[:wrapper] == wrapper[:digest] && matched[:complete] && matched[:dependencies]&.any?
    origin = NormalTailGraph.site(wrapper,wrapper[:fn].body.body.last)
    evidence = {summary:,element:many[:target],dispatch_complete:true,dependencies:[matched,*links,
      "closed association contents, nil owner raises on collection access, no rebinding or reflective mutation"]}
    result = RecordReuse.specialize(wrapper,summary,{origin=>evidence},blocks:true) or return
    result.merge(block:caller[:context],context:site,slot:,actual:,nullable_input:!!input,scope: :call)
  end
end
