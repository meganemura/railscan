# frozen_string_literal: true
require "prism"
require "digest"
require "json"

module FormatExits
  module_function

  def exits(fn)
    return unless !fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body
    terminal = fn.body.body.last
    return unless Prism::CallNode === terminal && terminal.name == :respond_to && !terminal.receiver && !terminal.arguments
    block = terminal.block
    return unless Prism::BlockNode === block && Prism::StatementsNode === block.body
    params = block.parameters&.parameters
    return unless params && params.compact_child_nodes.one? && Prism::RequiredParameterNode === params.requireds.first
    param = params.requireds.first.name
    return if fn.body.breadth_first_search { |n| %i[return_node break_node next_node redo_node retry_node yield_node].include?(n.type) }
    arms = {}
    block.body.body.each do |send|
      return unless Prism::CallNode === send && !send.arguments && !send.safe_navigation? &&
        Prism::LocalVariableReadNode === send.receiver && send.receiver.name == param &&
        send.receiver.depth.zero? && !arms.key?(send.name) && %i[html json rss xml text].include?(send.name)
      handler = send.block
      return unless Prism::BlockNode === handler && !handler.parameters && Prism::StatementsNode === handler.body
      tail = handler.body.body.last
      return unless Prism::CallNode === tail && tail.name == :render && !tail.receiver && !tail.block
      args = tail.arguments&.arguments
      return unless args&.one? && Prism::KeywordHashNode === args.first &&
        args.first.elements.all? { Prism::AssocNode === _1 && Prism::SymbolNode === _1.key }
      arms[send.name] = {source:Digest::SHA256.hexdigest(fn.location.slice),line:tail.location.start_line,column:tail.location.start_character_column,
        keywords:args.first.elements.map { _1.key.unescaped }}
    end
    arms unless arms.empty?
  end

  # Evidence must cover the actual receiver and every applicable declaration.
  def result(arms, declarations)
    return unless arms && arms.any? && arms.keys.sort == declarations.keys.sort
    return unless arms.all? do |format,site|
      proof = declarations.fetch(format)
      proof && proof[:site] == site && proof[:complete] == true && Array(proof[:returns]).uniq == ["::String"]
    end
    "::String"
  end
end

if $PROGRAM_NAME == __FILE__
  Dir["#{ARGV.fetch(0)}/app/controllers/**/*.rb"].sort.each do |src|
    tree = Prism.parse_file(src)
    raise src unless tree.success?
    nodes = [tree.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::DefNode).each do |fn|
      arms = FormatExits.exits(fn)
      next unless arms
      puts JSON.generate(file:src,sha:Digest::SHA256.file(src).hexdigest,name:fn.name,line:fn.location.start_line,arms:)
    end
  end
end
