# frozen_string_literal: true
require "prism"
require "digest"
require "set"

# A fresh ordinary hash with no default, confined to this activation.
# Absence, an external value and a value known to be nil are distinct.
module KeyedCells
  module_function
  def key(n)
    case n
    when Prism::SymbolNode then [:symbol,n.unescaped]
    when Prism::StringNode then [:string,n.unescaped]
    end
  end

  def scalar(n,params)
    case n
    when Prism::LocalVariableReadNode
      [n.name] if params.include?(n.name)
    when Prism::IntegerNode then ["::Integer"]
    when Prism::StringNode then ["::String"]
    when Prism::SymbolNode then ["::Symbol"]
    when Prism::NilNode then ["nil"]
    when Prism::TrueNode,Prism::FalseNode then ["bool"]
    when Prism::ParenthesesNode
      scalar(n.body.body.first,params) if n.body&.body&.one?
    when Prism::IfNode
      return unless Prism::LocalVariableReadNode === n.predicate && params.include?(n.predicate.name) &&
        Prism::ElseNode === n.subsequent && n.statements&.body&.one? && n.subsequent.statements&.body&.one?
      a = scalar(n.statements.body.first,params)
      b = scalar(n.subsequent.statements.body.first,params)
      a | b if a && b
    end
  end

  def infer(source,fn,polymorphic:false)
    return unless Prism::StatementsNode === fn.body && fn.body.body.size >= 2
    args = fn.parameters
    return if args && (args.requireds != args.compact_child_nodes || !args.requireds.all? { Prism::RequiredParameterNode === _1 })
    params = args ? args.requireds.map(&:name) : []
    heap = {}
    locals = {}
    log = []
    fn.body.body[0...-1].each do |stmt|
      at = stmt.location.start_offset
      if Prism::LocalVariableWriteNode === stmt
        return if params.include?(stmt.name)
        value = stmt.value
        case value
        when Prism::HashNode
          cells = {}
          value.elements.each do |pair|
            return unless Prism::AssocNode === pair
            k = key(pair.key) or return
            types = scalar(pair.value,params) or return
            cells[k] = types
            log << [pair.location.start_offset,at,k,types]
          end
          heap[at] = cells
          locals[stmt.name] = at
        when Prism::LocalVariableReadNode
          locals[stmt.name] = locals.fetch(value.name)
        when Prism::CallNode
          return unless value.name == :dup && !value.arguments && !value.block && !value.safe_navigation? &&
            Prism::LocalVariableReadNode === value.receiver
          heap[at] = heap.fetch(locals.fetch(value.receiver.name)).dup
          locals[stmt.name] = at
        else return
        end
        log << [at,:bind,stmt.name,locals[stmt.name]]
        next
      end
      conditional = Prism::IfNode === stmt
      if conditional
        return unless Prism::LocalVariableReadNode === stmt.predicate && params.include?(stmt.predicate.name) &&
          !stmt.subsequent && stmt.statements&.body&.one?
        stmt = stmt.statements.body.first
      end
      return unless Prism::CallNode === stmt && stmt.name == :[]= && !stmt.block && !stmt.safe_navigation? &&
        Prism::LocalVariableReadNode === stmt.receiver && stmt.arguments&.arguments&.size == 2
      owner = locals.fetch(stmt.receiver.name)
      cells = heap.fetch(owner)
      k = key(stmt.arguments.arguments.first) or return
      types = scalar(stmt.arguments.arguments.last,params) or return
      types = types | cells.fetch(k,[nil]) if conditional
      cells[k] = types
      log << [at,owner,k,types]
    end
    read = fn.body.body.last
    return unless Prism::CallNode === read && %i[fetch []].include?(read.name) && !read.block &&
      !read.safe_navigation? && Prism::LocalVariableReadNode === read.receiver && read.arguments&.arguments&.one?
    owner = locals.fetch(read.receiver.name)
    k = key(read.arguments.arguments.first) or return
    types = heap.fetch(owner).fetch(k,[nil])
    variables = types.grep(Symbol)
    return if variables.any? && (!polymorphic || params.size != 1 || variables.uniq != params)
    types = types.map { Symbol === _1 ? "X" : _1 }
    normal = types - [nil]
    missing = types.include?(nil)
    normal |= ["nil"] if missing && read.name == :[]
    return if normal.empty?
    {status: :conditional,source:Digest::SHA256.hexdigest(source),name:fn.name,at:read.message_loc.start_offset,
     owner:,key:k,variables:,normal:normal.sort,raises:missing && read.name == :fetch ? ["::KeyError"] : [],log:,
     requires:"fresh Hash, ordinary literal keys and hash equality, no escapes, standard dup, []=, [] and fetch"}
  rescue KeyError
    nil
  end
end
