# frozen_string_literal: true
require_relative "record_cells"

require_relative "copied_definition"
# A nominal Parameters type does not carry the filter. Keep it on the
# argument edge. This certificate must never stand alone as a public API.
module PermitChannel
  module_function

  # Whole supplied text, including nested and multiple assignments. A
  # positive match still requires the external writer census.
  def writes(node,name)
    queue = [node]
    hits = []
    queue.each do |n|
      queue.concat(n.compact_child_nodes)
      case n
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableAndWriteNode,
          Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableOperatorWriteNode,
          Prism::InstanceVariableTargetNode, Prism::LocalVariableWriteNode,
          Prism::LocalVariableAndWriteNode, Prism::LocalVariableOrWriteNode,
          Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
        hits << n.location.start_offset if n.name == name
      end
    end
    hits.sort
  end

  def calls(source)
    tree = Prism.parse(source)
    return unless tree.success?
    nodes = []
    queue = [tree.value]
    queue.each { |n| nodes << n if Prism::CallNode === n; queue.concat(n.compact_child_nodes) }
    nodes
  end

  def plan(source,client)
    obligations = []
    collect = ->(call,target) { obligations << [call.message_loc.start_offset,target] }
    row = trace(source,client,collect) or return
    row.slice(:owner,:source,:client,:key,:argument,:field,:at).merge(status: :open,obligations:)
  end

  def derive(source,client,api,boot,closed:,dispatch:)
    return unless closed && boot && api && dispatch
    return unless api[:scalar]&.include?("type scalar_parameter =") && api[:table] && api[:source]
    row = trace(source,client,dispatch) or return
    row.merge(status: :conditional,boot:,api:)
  end

  def trace(source,client,dispatch,site:nil,binding:nil)
    tree = Prism.parse(source)
    return unless tree.success? && tree.value.statements.body.one?
    cls = tree.value.statements.body.first
    return unless Prism::ClassNode === cls && Prism::StatementsNode === cls.body
    owner = cls.constant_path.slice
    defs = cls.body.body.grep(Prism::DefNode)
    return unless defs.map(&:name).uniq.size == defs.size
    init = defs.find { _1.name == :initialize && !_1.receiver }
    return unless Prism::StatementsNode === init&.body
    arg = init.parameters&.requireds&.first
    return unless Prism::RequiredParameterNode === arg
    write = init.body.body.first
    return unless Prism::InstanceVariableWriteNode === write
    read = write.value
    return unless Prism::CallNode === read && read.name == :[] && !read.block && !read.safe_navigation? &&
      Prism::LocalVariableReadNode === read.receiver && read.receiver.name == arg.name &&
      read.arguments&.arguments&.one? && Prism::SymbolNode === read.arguments.arguments.first
    key = read.arguments.arguments.first.unescaped
    return unless writes(tree.value,write.name) == [write.location.start_offset]
    constructors = calls(client)&.select { _1.name == :new && _1.receiver&.slice&.delete_prefix("::") == owner }
    constructors = constructors&.select { _1.message_loc.start_offset == site } if site
    return unless constructors && !constructors.empty?
    edges = constructors.map do |call|
      return unless !call.block && !call.safe_navigation? && dispatch.call(call,"::#{owner}.new")
      input = call.arguments&.arguments&.first
      return unless input
      if binding
        return unless Prism::LocalVariableReadNode === input && input.name == binding[:param] && input.depth.zero?
        input = binding[:element]
      end
      at = input.location.start_offset
      if Prism::HashNode === input
        return unless input.elements.any? && input.elements.all? { Prism::AssocNode === _1 &&
          Prism::SymbolNode === _1.key && Prism::IntegerNode === _1.value && _1.key.unescaped != key }
        {at:,input:"::Hash[::Symbol, ::Integer]",value:"nil"}
      else
        helper = nil
        if Prism::CallNode === input && !input.receiver && !input.arguments && !input.block
          body = Prism.parse(client).value.statements.body
          return unless body.one? && Prism::ClassNode === body.first
          methods = body.first.body.body.grep(Prism::DefNode).select { _1.name == input.name }
          return unless methods.one? && !methods.first.parameters && !methods.first.receiver &&
            Prism::StatementsNode === methods.first.body && methods.first.body.body.one? &&
            dispatch.call(input,"::#{body.first.constant_path.slice}##{input.name}")
          helper = input.name
          input = methods.first.body.body.first
        end
        return unless Prism::CallNode === input && input.name == :permit && !input.block && !input.safe_navigation? &&
          Prism::CallNode === input.receiver && input.receiver.slice == "params" &&
          input.arguments&.arguments&.all? { Prism::SymbolNode === _1 } &&
          input.arguments.arguments.any? { _1.unescaped == key } &&
          dispatch.call(input,"::ActionController::Parameters#permit") &&
          dispatch.call(input.receiver,"::ActionController::StrongParameters#params")
        {at:,helper:,filters:input.arguments.arguments.map(&:unescaped),filter:input.location.start_offset,input:"::ActionController::Parameters",value:"::ActionController::scalar_parameter?"}
      end
    end
    scalar = edges.find { _1[:filter] } || (site && edges.first) or return
    {owner:,key:,field:write.name,argument:arg.name,edges:,
     source:Digest::SHA256.hexdigest(source),client:Digest::SHA256.hexdigest(client),
     at:read.location.start_offset,input:edges.map { _1[:input] }.uniq.join(" | "),type:scalar[:value],
     requires:"complete constructors and dispatch, no external writes or mutation, standard request and symbol filters, cold nil"}
  end
  private_class_method :trace

  def allocations(node)
    case node
    when Prism::CallNode
      return if node.block || node.safe_navigation? || node.name != :new || !node.message_loc
      [node.message_loc.start_offset]
    when Prism::IfNode
      return unless Prism::LocalVariableReadNode === node.predicate &&
        Prism::ElseNode === node.subsequent && node.statements&.body&.one? &&
        node.subsequent.statements&.body&.one?
      yes = allocations(node.statements.body.first) or return
      no = allocations(node.subsequent.statements.body.first) or return
      yes + no
    end
  end

  # Only prefix guards. Rescue and ensure are not ordinary statement
  # lists. Unknown calls and nonliteral return expressions stay open.
  def guard_exit(node,dispatch)
    return unless (Prism::IfNode === node || Prism::UnlessNode === node) &&
      Prism::LocalVariableReadNode === node.predicate && node.statements&.body&.one?
    return if Prism::IfNode === node ? node.subsequent : node.else_clause
    term = node.statements.body.first
    case term
    when Prism::ReturnNode
      args = term.arguments&.arguments || []
      return unless args.empty? || (args.one? && Prism::NilNode === args.first)
      {at:term.location.start_offset,normal:"nil"}
    when Prism::CallNode
      return unless term.name == :raise && !term.receiver && !term.block &&
        term.arguments&.arguments&.one? && Prism::StringNode === term.arguments.arguments.first
      return unless dispatch.call(term,"::Kernel#raise")
      {at:term.location.start_offset,exception:"::Kernel#raise"}
    end
  end

  # Follow an exact, argument-free chain in the model. Do not assume
  # that a method returning to the same selector terminates.
  def reader(source,outer,dispatch,aliases: {})
    parsed = Prism.parse(source)
    return unless parsed.success? && parsed.value.statements.body.one?
    cls = parsed.value.statements.body.first
    return unless Prism::ClassNode === cls && Prism::StatementsNode === cls.body
    methods = cls.body.body.grep(Prism::DefNode)
    return unless methods.map(&:name).uniq.size == methods.size
    calls = []
    # Saturate the reachable equations. Every finite normal result must
    # come from a projection leaf. A back edge is not itself a leaf.
    queue = [outer]
    expanded = {}
    leaves = []
    queue.each do |expr|
      if Prism::IfNode === expr
        return unless Prism::InstanceVariableReadNode === expr.predicate &&
          Prism::ElseNode === expr.subsequent && expr.statements&.body&.one? &&
          expr.subsequent.statements&.body&.one?
        queue << expr.statements.body.first << expr.subsequent.statements.body.first
        next
      end
      return unless Prism::CallNode === expr && !expr.block && !expr.safe_navigation?
      if expr.name == :[]
        call = expr.receiver
        return unless Prism::CallNode === call && !call.arguments && !call.block && !call.safe_navigation? &&
          expr.arguments&.arguments&.one? && Prism::SymbolNode === expr.arguments.arguments.first
        if calls.any?
          target = "::#{cls.constant_path.slice}##{call.name}"
          return if call.receiver || !dispatch || !dispatch.call(call,target)
          calls << [call.message_loc.start_offset,target]
        end
        row = RecordCells.shape(source,call.name)
        return unless row && row[:params].empty?
        cell = row[:fields][expr.arguments.arguments.first.unescaped]
        return unless cell && cell.first == :field
        leaves << [calls.empty? ? call : outer,cell,row[:owner]]
        next
      end
      return if expr.arguments || (expr != outer && expr.receiver)
      fn = CopiedDefinition.lookup(source,cls,expr.name,aliases)
      return unless fn && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
      target = "::#{cls.constant_path.slice}##{expr.name}"
      return if expr != outer && !(dispatch && dispatch.call(expr,target))
      calls << [expr.message_loc.start_offset,target]
      next if expanded[target]
      expanded[target] = true
      queue << fn.body.body.first
    end
    return unless leaves.any? && leaves.map { _1[1][1] }.uniq.one?
    [*leaves.first,calls,leaves.map { _1[1] }]
  end

  def single_block(expr)
    return unless Prism::CallNode === expr && !expr.safe_navigation? && !expr.arguments &&
      Prism::BlockNode === expr.block
    block = expr.block
    return unless Prism::StatementsNode === block.body && block.body.body.one? &&
      Prism::BlockParametersNode === block.parameters && block.parameters.locals.empty?
    args = block.parameters.parameters
    return unless args && args.requireds.one? && args.requireds == args.compact_child_nodes &&
      Prism::RequiredParameterNode === args.requireds.first
    [block.body.body.first,args.requireds.first.name]
  end

  def mapped(expr,dispatch,methods,owner)
    outer = single_block(expr) or return
    via = nil
    unless expr.receiver
      helper = methods.find { _1.name == expr.name && !_1.receiver && !_1.parameters }
      return unless helper && Prism::StatementsNode === helper.body && helper.body.body.one?
      target = "::#{owner}##{expr.name}"
      return unless dispatch.call(expr,target)
      inner = helper.body.body.first
      pair = single_block(inner) or return
      send,param = pair
      return unless Prism::YieldNode === send && send.arguments&.arguments&.one?
      value = send.arguments.arguments.first
      return unless Prism::LocalVariableReadNode === value && value.name == param && value.depth.zero?
      via = {target:,at:expr.message_loc.start_offset,yield_at:send.location.start_offset,param:}
      expr = inner
    end
    return unless expr.name == :map && Prism::ArrayNode === expr.receiver &&
      expr.receiver.elements.any? && dispatch.call(expr,"::Array#map")
    {read:outer.first,param:outer.last,at:expr.message_loc.start_offset,via:,elements:expr.receiver.elements}
  end

  # Caller closure and visibility are supplied independently. A single
  # unaccounted entry invalidates the formal type.
  def incoming(fn,client,dispatch,owner,closed)
    return unless closed.include?(fn.name) && fn.parameters && fn.parameters.requireds.one? &&
      fn.parameters.requireds == fn.parameters.compact_child_nodes &&
      Prism::RequiredParameterNode === fn.parameters.requireds.first
    uses = calls(client).select { _1.name == fn.name }
    return if uses.empty?
    target = "::#{owner}##{fn.name}"
    elements = uses.map do |use|
      return if use.block || use.receiver || !use.arguments&.arguments&.one? || !dispatch.call(use,target)
      use.arguments.arguments.first
    end
    {param:fn.parameters.requireds.first.name,elements:,target:,at:fn.location.start_offset,
      callers:uses.map { _1.message_loc.start_offset }}
  end

  # Exact sites never authorize an annotation on the class or its inputs.
  def projections(source,client,api,boot,dispatch:,fresh:,model_dispatch:nil,aliases: {},closed_private: [])
    return unless fresh && boot && api && api[:source] && api[:table] && api[:scalar]&.include?("type scalar_parameter =")
    parsed = Prism.parse(client)
    return unless parsed.success? && parsed.value.statements.body.one?
    cls = parsed.value.statements.body.first
    return unless Prism::ClassNode === cls && Prism::StatementsNode === cls.body
    methods = cls.body.body.grep(Prism::DefNode)
    return unless methods.map(&:name).uniq.size == methods.size
    methods.filter_map do |fn|
      next if fn.receiver || !fn.body.is_a?(Prism::StatementsNode)
      statements = fn.body.body.dup
      exits = []
      while statements.size > 1 && (exit_fact = guard_exit(statements.first,dispatch))
        exits << exit_fact
        statements.shift
      end
      map = mapped(statements.last,dispatch,methods,cls.constant_path.slice)
      next if map && (statements.size != 1 || exits.any?)
      route = reader(source,map ? map[:read] : statements.last,model_dispatch,aliases:) or next
      call,cell,owner,chain,leaves = route
      make = call.receiver
      copies = []
      statements[0...-1].reverse_each do |assignment|
        break unless Prism::LocalVariableReadNode === make && Prism::LocalVariableWriteNode === assignment &&
          make.name == assignment.name && make.depth.zero? && assignment.depth.zero?
        copies << [assignment.location.start_offset,make.location.start_offset]
        make = assignment.value
      end
      next unless copies.size == statements.size - 1
      sites = allocations(make) or next
      hits = []
      check = lambda do |node,target|
        next unless dispatch.call(node,target)
        hits << [node.message_loc.start_offset,target]
      end
      formal = incoming(fn,client,dispatch,cls.constant_path.slice,closed_private) unless map
      if formal
        next unless sites.one? && statements.size == 1 && exits.empty?
        paths = formal[:elements].map do |element|
          trace(source,client,check,site:sites.first,binding:{param:formal[:param],element:})
        end
      elsif map
        next unless sites.one?
        paths = map[:elements].map do |element|
          trace(source,client,check,site:sites.first,binding:{param:map[:param],element:})
        end
      else
        paths = sites.map { |site| trace(source,client,check,site:) }
      end
      next unless paths.all? { _1 && _1[:field] == cell[1] } && check.call(call,"::#{owner}##{call.name}")
      types = paths.map { _1[:type] }.uniq
      types |= exits.filter_map { _1[:normal] }
      type = types.one? ? types.first : types.find { _1.end_with?("?") }
      next unless type && types.all? { _1 == type || _1 == "nil" }
      if map
        map = {via:map[:via],input:paths.map { _1[:input] }.uniq.join(" | "),param:map[:param],at:map[:at],target:"::Array#map",element:type,
               origins:map[:elements].map { _1.location.start_offset }}
        type = "::Array[#{type}]"
      end
      formal = formal.except(:elements).merge(input:paths.map { _1[:input] }.uniq.join(" | ")) if formal
      {status: :conditional,boot:,api:,formal:,map:,method:fn.name,sites:,hits:,chain:,aliases:,leaves:,exits:,copies:,cell:,type:,
       paths:paths.map { _1.except(:requires) },requires:"exact ordinary construction, stable initializer write, fresh record, standard indexing, no escape or mutation"}
    end
  end

  # A break in the supplied block can return its value from the yielding
  # method. A type variable for ordinary block returns does not cover it.
  def yielding_contract(site,client,dispatch:,closed:)
    via = site.dig(:map,:via) or return
    return unless closed && site[:paths].all? { _1[:client] == Digest::SHA256.hexdigest(client) }
    name = via[:target].split("#").last
    uses = calls(client)&.select { _1.name.to_s == name }
    return unless uses && uses.any?
    sites = uses.map do |use|
      return unless !use.receiver && dispatch.call(use,via[:target])
      block = single_block(use) or return
      # Accept only the uninterrupted projection fragment. In particular
      # there is no nested block, control transfer, write or eval.
      queue = [block.first]
      queue.each do |node|
        case node
        when Prism::CallNode
          return unless !node.block && !node.safe_navigation? && node.receiver
        when Prism::ArgumentsNode, Prism::ConstantReadNode, Prism::LocalVariableReadNode, Prism::SymbolNode
        else return
        end
        queue.concat(node.compact_child_nodes)
      end
      use.message_loc.start_offset
    end
    input = site[:map].fetch(:input)
    method = "[T] () ?{ (#{input}) -> T } -> ::Array[T]"
    RBS::Parser.parse_method_type(method)
    {method:,via:,sites:,requires:"closed calls with ordinary blocks, no nonlocal exit, mutation or escape"}
  end

  def return_edges(site,client)
    formal = site[:formal] or return []
    return [] unless site[:paths].size == formal[:callers].size && site[:paths].all? { _1[:client] == Digest::SHA256.hexdigest(client) }
    tree = Prism.parse(client)
    return [] unless tree.success? && tree.value.statements.body.one?
    methods = tree.value.statements.body.first.body.body.grep(Prism::DefNode)
    methods.filter_map do |fn|
      next if fn.receiver || fn.parameters || !fn.body.is_a?(Prism::StatementsNode) || !fn.body.body.one?
      call = fn.body.body.first
      next unless Prism::CallNode === call && call.name == site[:method] && !call.receiver &&
        !call.block && call.arguments&.arguments&.one?
      index = formal[:callers].index(call.message_loc.start_offset) or next
      path = site[:paths].fetch(index)
      next unless path[:edges].one? && path[:edges].first[:at] == call.arguments.arguments.first.location.start_offset
      {method:fn.name,type:path[:type],site:formal[:callers][index],via:formal[:target],origin:index}
    end
  end
end
