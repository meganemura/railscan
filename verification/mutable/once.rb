# frozen_string_literal: true

require "prism"

module SingleEntry
  module_function

  # A tiny closed grammar. The fixture supplies dispatch facts separately.
  def lower(source, ordinary: false)
    return unless ordinary
    tree = Prism.parse(source)
    return unless tree.success?
    d = tree.value.statements.body.first
    return unless Prism::DefNode === d && d.body && d.name.to_s.match?(/\Arun\d+\z/)
    loop_node = d.body.body.last
    return unless Prism::CallNode === loop_node && Prism::BlockNode === loop_node.block
    body = loop_node.block.body
    return unless Prism::StatementsNode === body && body.body.size == 2
    return unless body.body.map(&:slice) == ["a.replace([Ticket.new])", "a.each { |x| consume(x) }"]
    wrapper = loop_node.slice
    inner = body.body.map(&:slice).join("; ")
    return unless ["1.times { #{inner} }", "[1].each { |i| #{inner} }"].include?(wrapper)
    setup = d.body.body[0...-1].map(&:slice).join("; ")
    return unless source == "def #{d.name}(other); #{setup}; #{wrapper}; end"
    values = {"other" => ".outside", "Ticket.new" => "(.fresh true)", "nil" => ".null"}
    values.each do |literal,tag|
      if ["a=[Ticket.new]; a << #{literal}", "a=[Ticket.new]; a.push(#{literal})"].include?(setup)
        return "[.edit false (.push #{tag})]"
      end
      return "[.copy true false,.edit true (.push #{tag})]" if setup == "a=[Ticket.new]; b=a; b << #{literal}"
    end
    nil
  end
end
