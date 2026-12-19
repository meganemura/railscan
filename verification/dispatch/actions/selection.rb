require_relative "exits"
class Selection < Exits
  def initialize(selected:nil, **options)
    super(**options)
    @selected = selected
  end
  FORMATS = [:html,:json,:rss,:svg,:any].freeze
  def visit(n)
    return super unless Prism::CallNode === n && n.name == :respond_to && !n.receiver
    throw :gap,"selection unavailable" if @off.include?(:respond_to)
    block = n.block
    throw :gap,"unsupported collector" unless Prism::BlockNode === block && !n.arguments && Prism::StatementsNode === block.body
    list = block.parameters&.parameters
    throw :gap,"collector binding" unless list && list.compact_child_nodes.one? && list.requireds.one?
    parameter = list.requireds.first.name
    seen = []
    paths = []
    block.body.body.each do |stmt|
      if seen.empty? && Prism::LocalVariableWriteNode === stmt && stmt.name != parameter
        inspect_nested(stmt)
        throw :gap,"collector escape" if stmt.breadth_first_search { Prism::LocalVariableReadNode === _1 && _1.name == parameter }
        next
      end
      throw :gap,"unknown format" unless Prism::CallNode === stmt && Prism::LocalVariableReadNode === stmt.receiver &&
        stmt.receiver.name == parameter && !stmt.arguments && !stmt.safe_navigation? &&
  def initialize(selected:nil, **options)
    super(**options)
    @selected = selected
  end
        FORMATS.include?(stmt.name) && !seen.include?(stmt.name)
      seen << stmt.name
      arm = stmt.block
      throw :gap,"unsupported arm" if arm && (!(Prism::BlockNode === arm) || arm.parameters)
      next if @selected && stmt.name != @selected
      exits = visit(arm&.body)
      @trace << ["selected",stmt.name,stmt.location.start_offset,exits.map { _1.to_h }]
      paths |= exits.map { _1.with(needs:_1.needs | ["respond_to/#{stmt.name}"]) }
    end
    throw :gap,"empty selection" if seen.empty?
    paths
  end
end
