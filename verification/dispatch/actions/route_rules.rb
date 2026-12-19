require_relative "selection"

require_relative "reaching"
class Routes < Selection
  include Reaching

  def truth(v)
    v.type == "bool" ? [true,false] : super
  end
  PARAM = "::ActionController::Parameters"
  def initialize(index,owner,off,helpers)
    super(off:off,helpers:helpers)
    @index,@owner = index,owner
  end

  def resolve(name)
    chain = []
    owner = @owner
    until owner == "::ActionController::Base"
      row = @index[owner]
      return unless row && !chain.include?(row[:id])
      chain << row[:id]
      defs = row[:defs].select { _1.name == name }
      return [chain,defs.first] if defs.one?
      return if defs.any?
      owner = row[:parent]
    end
    [chain,nil]
  end

  def params(n)
    return unless Prism::CallNode === n && n.name == :params && !n.receiver && !n.arguments && !n.block
    chain,target = resolve(:params)
    chain if chain && !target
  end

  def permit(n)
    return unless Prism::CallNode === n && !n.block && !n.safe_navigation? && n.arguments
    base = n.receiver
    deps = []
    if n.name == :permit
      if Prism::CallNode === base && base.name == :require && !base.block && !base.safe_navigation? &&
        base.arguments&.arguments&.one? && Prism::SymbolNode === base.arguments.arguments.first
        deps << :require
        base = base.receiver
      end
    elsif n.name == :expect
      args = n.arguments.arguments
      return unless args.one? && Prism::KeywordHashNode === args.first && args.first.elements.one?
      field = args.first.elements.first
      return unless Prism::AssocNode === field && Prism::SymbolNode === field.key &&
        Prism::ArrayNode === field.value && field.value.elements.any? && field.value.elements.all? { Prism::SymbolNode === _1 }
    else
      return
    end
    chain = params(base)
    deps += [:params,n.name]
    return unless chain && (@off & deps).empty?
    inspect_nested(n)
    value(n,PARAM,chain+deps.map(&:to_s))
  end

  def visit(n)
    if Prism::StatementsNode === n && !@off.include?(:local)
      joined = numeric_join(n)
      return joined if joined
      first,*rest = n.body
      if Prism::LocalVariableWriteNode === first && Prism::LocalVariableReadNode === rest.last &&
         rest.last.name == first.name && (fact = permit(first.value))
        middle = rest.take(rest.size-1)
        if middle.all? { |x| Prism::CallNode === x && !x.breadth_first_search { |y| Prism::LocalVariableWriteNode === y || Prism::BlockNode === y && y.parameters } }
          inspect_nested(n)
          return fact.map { _1.with(needs:_1.needs+["stable local binding"]) }
        end
      end
    end
    return super unless Prism::CallNode === n
    if !n.block && !n.safe_navigation? && !@off.include?(n.name) &&
       ((n.name == :except && n.arguments&.arguments&.all? { Prism::SymbolNode === _1 }) ||
        (n.name == :blank? && !n.arguments)) && Prism::CallNode === n.receiver &&
       !n.receiver.receiver && !n.receiver.arguments && !n.receiver.block &&
       @helpers.dig(n.receiver.name,:types) == [PARAM]
      deps = [@helpers.fetch(n.receiver.name)[:id],"Parameters/#{n.name}"]
      return value(n,n.name == :except ? PARAM : "bool",deps)
    end
    if n.name == :merge && !@off.include?(:merge) && !n.block && !n.safe_navigation? &&
       n.arguments&.arguments&.one? && Prism::KeywordHashNode === n.arguments.arguments.first &&
       (base = permit(n.receiver))
      inspect_nested(n)
      return value(n,PARAM,base.first.needs+["Parameters/merge"])
    end
    fact = permit(n)
    return fact if fact
    if !n.receiver && !n.block && n.arguments&.arguments&.one? && !@off.include?(:forward)
      chain,target = resolve(n.name)
      list = target&.parameters
      if list && list.requireds.one? && list.compact_child_nodes.one? && Prism::StatementsNode === target.body && target.body.body.one?
        stmt = target.body.body.first
        if Prism::InstanceVariableWriteNode === stmt && Prism::LocalVariableReadNode === stmt.value && stmt.value.name == list.requireds.first.name
          inspect_nested(n)
          return visit(n.arguments.arguments.first).map { _1.with(needs:_1.needs+chain+["argument identity/#{target.name_loc.start_offset}"]) }
        end
      end
    end
    super
  end
end
