# frozen_string_literal: true
require_relative "heap_frame"
require "prism"
require "digest"

module TxNormal
  module_function

  def match(node,rows,target)
    return unless Prism::CallNode === node && !node.safe_navigation?
    return unless node.name.to_s == target.split(/[.#]/).last
    hits = rows.select { _1[:line] == node.message_loc.start_line && _1[:name].to_s == node.name.to_s }
    return unless hits.one? && hits.first[:kind].to_s == "typed" && hits.first[:reached] == [target]
    {offset:node.message_loc.start_offset,target:}
  end

  def projections(rbs,model)
    require "rbs"
    classes = RBS::Parser.parse_signature(rbs).last.select do |d|
      RBS::AST::Declarations::Class === d && d.name.to_s == model
    end
    return {} unless classes.one?
    methods = classes.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.kind == :instance }
    methods.group_by(&:name).each_with_object({}) do |(name,defs),out|
      next unless defs.one? && defs.first.overloads.one?
      method = defs.first.overloads.first.method_type
      next unless method.to_s.match?(/\A\(\) -> ::[A-Z]\w*(?:::[A-Z]\w*)*\??\z/)
      out["#{model}##{name}"] = {type:method.type.return_type.to_s,rbs:Digest::SHA256.hexdigest(rbs),
        line:defs.first.location.start_line}
    end
  end

  # The result of a non-terminal each is discarded. next and break
  # target that iterator. A return still targets the enclosing method.
  def iterator(call,rows,terminal:false,bound:nil,readers:{})
    return unless Prism::CallNode === call && call.name == :each && !call.arguments &&
      Prism::BlockNode === call.block && Prism::StatementsNode === call.block.body &&
      (Prism::LocalVariableReadNode === call.receiver || Prism::ArrayNode === call.receiver)
    edge = match(call,rows,"::Array#each") or return
    if Prism::ArrayNode === call.receiver
      return unless call.receiver.elements.all? { [Prism::IntegerNode,Prism::StringNode,Prism::LocalVariableReadNode].include?(_1.class) }
    end
    if terminal && bound
      edge[:receiver] = bound
    elsif terminal
      return unless Prism::ArrayNode === call.receiver
      elements = call.receiver.elements.map do |item|
        {Prism::IntegerNode=>"::Integer",Prism::StringNode=>"::String"}[item.class] or return
      end
      return if elements.empty?
      edge[:receiver] = "::Array[#{elements.uniq.join(" | ")}]"
    end
    params = call.block.parameters

    if params && !(Prism::ItParametersNode === params)
      return unless Prism::BlockParametersNode === params && params.locals.empty? &&
        params.parameters && params.parameters.compact_child_nodes.all? { Prism::RequiredParameterNode === _1 }
    end
    if bound && params
      if Prism::ItParametersNode === params
        slot = :it
      elsif params.parameters.requireds.one?
        slot = params.parameters.requireds.first.name
      end
      edge[:yielded] = {slot:,type:bound.delete_prefix("::Array[").delete_suffix("]")} if slot
    end
    exits = []

    accepted = []
    queue = [call.block.body]
    queue.each do |node|
      case node
      when Prism::NextNode
        exits << {at:node.location.start_offset,kind:node.type,target:edge[:offset]}
      when Prism::BreakNode,Prism::ReturnNode
        if Prism::BreakNode === node && !terminal
          exits << {at:node.location.start_offset,kind:node.type,target:edge[:offset]}
          queue.concat(node.compact_child_nodes)
          next
        end
        args = node.arguments&.arguments || []
        return if args.size > 1
        type = args.empty? ? "nil" : {Prism::SymbolNode=>"::Symbol",Prism::StringNode=>"::String",
          Prism::IntegerNode=>"::Integer",Prism::NilNode=>"nil",Prism::FalseNode=>"false",Prism::TrueNode=>"true"}[args.first.class]
        arg = args.first
        if !type && slot
          projected = nil
          if Prism::CallNode === arg && !arg.arguments && !arg.block && !arg.safe_navigation?
            receiver = arg.receiver
            target = "#{edge[:yielded][:type]}##{arg.name}"
            fact = readers[target] or return
            sites = rows.select { _1[:line] == arg.message_loc.start_line && _1[:name].to_s == arg.name.to_s }
            return unless sites.one? && ((sites.first[:kind].to_s == "untyped" && sites.first[:reached] == []) ||
              match(arg,rows,target))
            (edge[:reads] ||= []) << fact.merge(target:,offset:arg.message_loc.start_offset,
              requires:"loaded row, no STI or reader override, generated contract valid",observed:sites.first[:kind])
            accepted << arg
            arg = receiver
            projected = fact[:type]
          end
          captured = Prism::ItParametersNode === params ? Prism::ItLocalVariableReadNode === arg :
            (Prism::LocalVariableReadNode === arg && arg.name == slot && arg.depth.zero?)
          type = projected&.delete_suffix("?") || edge[:yielded][:type] if captured
        end
        return unless type

        exits << {at:node.location.start_offset,kind:node.type,target:(Prism::ReturnNode === node ? :method : edge[:offset]),type:}
      when Prism::CallNode
        return if (bound && !accepted.include?(node)) || node.block || node.safe_navigation?
      when Prism::ItLocalVariableReadNode,Prism::IfNode,Prism::UnlessNode,Prism::ElseNode,Prism::StatementsNode,
           Prism::ArgumentsNode,Prism::LocalVariableReadNode,Prism::SymbolNode,Prism::StringNode,
           Prism::IntegerNode,Prism::NilNode,Prism::FalseNode,Prism::TrueNode
      else return
      end
      queue.concat(node.compact_child_nodes)
    end
    edge.merge(exits:)
  end

  # A fresh empty branch contributes no elements until the first mutation.
  # Limit the use to one immediate each without calls or writes.
  def joined(body,rows,contracts)
    return unless body.size == 2
    write,tail = body
    return unless Prism::LocalVariableWriteNode === write && write.depth.zero?
    branch = write.value
    return unless Prism::IfNode === branch && Prism::LocalVariableReadNode === branch.predicate &&
      Prism::ElseNode === branch.subsequent
    arms = [branch.statements,branch.subsequent.statements]
    return unless arms.all? { _1&.body&.one? }
    array,query = arms.map { _1.body.first }.partition { Prism::ArrayNode === _1 && _1.elements.empty? }
    return unless array.one? && query.one?
    call = query.first
    return unless Prism::CallNode === call && call.name == :to_a && !call.arguments && !call.block
    queue = [call.receiver].compact
    return unless queue.all? do |part|
      queue.concat(part.compact_child_nodes)
      [Prism::ArgumentsNode,Prism::ConstantReadNode,Prism::LocalVariableReadNode,
       Prism::KeywordHashNode,Prism::AssocNode,Prism::SymbolNode,Prism::IntegerNode].include?(part.class) ||
       (Prism::CallNode === part && !part.block && !part.safe_navigation?)
    end
    hits = contracts.filter_map do |target,type|
      next unless String === target && target.end_with?("#to_a") && type.match?(/\A::Array\[::[A-Z]\w*(?:::[A-Z]\w*)*\]\z/)
      edge = match(call,rows,target) or next
      edge.merge(type:,empty:array.first.location.start_offset,write:write.location.start_offset)
    end
    return unless hits.one?
    if Prism::IfNode === tail
      return unless Prism::LocalVariableReadNode === tail.predicate && !tail.subsequent && tail.statements&.body&.one?
      tail = tail.statements.body.first
    end
    return unless Prism::CallNode === tail && Prism::LocalVariableReadNode === tail.receiver &&
      tail.receiver.depth.zero? && tail.receiver.name == write.name
    edge = iterator(tail,rows,terminal:true,bound:hits.first[:type],readers:contracts.fetch(:readers,{})) or return
    [hits.first,edge]
  end

  def field_read(read,parsed,known)
    nodes = [parsed.value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.grep(Prism::CallNode).any? do |n|
      [:instance_variable_set,:remove_instance_variable,:eval,:binding,:attr_writer,:attr_accessor,
       :class_eval,:module_eval,:instance_eval,:define_method].include?(n.name)
    end
    writes = nodes.select do |n|
      n.respond_to?(:name) && n.name == read.name && !(Prism::InstanceVariableReadNode === n)
    end
    return if writes.empty?
    inputs = writes.map do |n|
      return unless Prism::InstanceVariableWriteNode === n
      source = known.values.find { _1[:write] == n.location.start_offset } or return
      source[:normal]
    end
    values = (inputs.flatten + ["nil"]).uniq
    [values,[{field:read.name,at:read.location.start_offset,writers:writes.map { _1.location.start_offset },
      requires:"all writers visible, no inherited, generated, reflective or external mutations; include initial nil"}]]
  end

  # Context-sensitive read after a sequence of self calls whose last
  # action is an assignment. Never export the local state to other calls.
  def post_read(fn,methods,known,owner,rows)
    calls = fn.body.body
    read = calls.last
    return unless Prism::CallNode === read && !read.receiver && !read.block && !read.arguments
    defs = methods.select { _1.name == read.name }
    return unless defs.one? && !defs.first.parameters
    body = defs.first.body
    return unless Prism::StatementsNode === body && body.body.one?
    field = body.body.first
    return unless Prism::InstanceVariableReadNode === field
    last = match(read,rows,"::#{owner}##{read.name}") or return
    parameter = nil
    normal = nil
    deps = calls[0...-1].map do |call|
      return unless Prism::CallNode === call && !call.receiver && !call.block && call.arguments&.arguments&.one?
      summary = known[call.name] or return
      first = summary[:deps].first
      return unless (first[:open_store] || first[:store]) == field.name
      edge = match(call,rows,"::#{owner}##{call.name}") or return
      arg = call.arguments.arguments.first
      local = Prism::LocalVariableReadNode === arg && arg.depth.zero? &&
        fn.parameters&.requireds&.one? && fn.parameters.requireds.first.name == arg.name
      literal = {Prism::StringNode=>"::String",Prism::IntegerNode=>"::Integer",Prism::TrueNode=>"true",
        Prism::FalseNode=>"false",Prism::NilNode=>"nil"}[arg.class]
      return unless local || literal
      parameter = local && summary[:parameter] ? arg.name : nil
      normal = summary[:parameter] && literal ? [literal] : summary[:normal]
      edge.merge(assigned:field.name,value:normal,argument:arg.location.start_offset)
    end
    deps << last.merge(read:field.name,at:field.location.start_offset,
      requires:"same self, exact bodies, no intervening writer or concurrent mutation")
    [normal,parameter,deps]
  end

  def analyze(text,owner,rows,contracts,boot,polymorphic:false,identity:false,fields:true,post:false)
    parsed = Prism.parse(text)
    return {} unless parsed.success? && boot
    classes = parsed.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == owner }
    methods = classes.flat_map { _1.body&.body.to_a.grep(Prism::DefNode) }.reject(&:receiver)
    known = {}
    round = 0
    loop do
      round += 1
      additions = {}
      methods.each do |fn|
        next if known.key?(fn.name) || !methods.one? { _1.name == fn.name }
        next unless Prism::StatementsNode === fn.body && (fn.body.body.one? || post)
        next if fn.parameters && (fn.parameters.compact_child_nodes != fn.parameters.requireds ||
          !fn.parameters.requireds.all? { Prism::RequiredParameterNode === _1 })
        node = fn.body.body.first
        parameter = nil
        write = nil
        if fn.body.body.size > 1
          post_result = post_read(fn,methods,known,owner,rows) or next
          normal,parameter,deps = post_result
        elsif identity && Prism::InstanceVariableWriteNode === node &&
            Prism::LocalVariableReadNode === node.value && node.value.depth.zero? &&
            fn.parameters&.requireds&.one? && fn.parameters.requireds.first.name == node.value.name
          parameter = node.value.name
          normal = ["Result"]
          # This is a summary of the expression, never a concrete storage type.
          deps = [{at:node.location.start_offset,via:"assignment",param:parameter,open_store:node.name}]
        elsif fields && Prism::InstanceVariableWriteNode === node
          call = node.value
          next unless Prism::CallNode === call && !call.receiver && !call.block &&
            call.arguments&.arguments.to_a.all? { Prism::LocalVariableReadNode === _1 }
          fact = known[call.name] or next
          next if fact[:parameter]
          edge = match(call,rows,"::#{owner}##{call.name}") or next
          write = node.location.start_offset
          normal = fact[:normal]
          deps = [edge.merge(store:node.name)]
        elsif fields && Prism::InstanceVariableReadNode === node
          result = field_read(node,parsed,known) or next
          normal,deps = result
        elsif Prism::CallNode === node && !node.receiver && !node.block && node.arguments&.arguments&.one? &&
            (generic = known[node.name]) && generic[:parameter]
          edge = match(node,rows,"::#{owner}##{node.name}") or next
          argument = node.arguments.arguments.first
          actual = {Prism::StringNode=>"::String",Prism::IntegerNode=>"::Integer",Prism::NilNode=>"nil",
                    Prism::SymbolNode=>"::Symbol"}[argument.class] or next
          normal = generic[:normal].map { _1 == "Result" ? actual : _1 }.uniq
          deps = [edge.merge(actual:,at:argument.location.start_offset)]
        elsif Prism::IfNode === node && Prism::LocalVariableReadNode === node.predicate &&
            Prism::ElseNode === node.subsequent
          parts = [node.statements,node.subsequent.statements].map do |arm|
            next unless arm&.body&.one?
            call = arm.body.first
            next unless Prism::CallNode === call && !call.receiver && !call.block &&
              call.arguments&.arguments.to_a.all? { Prism::LocalVariableReadNode === _1 }
            fact = known[call.name] or next
            next if fact[:parameter]
            edge = match(call,rows,"::#{owner}##{call.name}") or next
            [edge,fact[:normal]]
          end
          next if parts.include?(nil)
          normal = parts.flat_map(&:last).uniq
          deps = parts.map(&:first)
        else
          next unless Prism::CallNode === node && !node.receiver && !node.arguments &&
            Prism::BlockNode === node.block && !node.block.parameters && Prism::StatementsNode === node.block.body
          tx = match(node,rows,"::ActiveRecord::Transactions#transaction") or next
          body = node.block.body.body
          tail = body.last
          if (pair = joined(body,rows,contracts))
            binding,iteration = pair
            deps = [tx,binding,iteration]
            normal = [iteration[:receiver],"nil",*iteration[:exits].filter_map { _1[:type] }]
            body = [tail]
          elsif (iteration = iterator(tail,rows,terminal:true))
            deps = [tx,iteration]
            normal = [iteration[:receiver],"nil",*iteration[:exits].filter_map { _1[:type] }]
          else
            next unless Prism::CallNode === tail && !tail.block
            target = "::ActiveRecord::Relation##{tail.name}"
            type = contracts[target] or next
            edge = match(tail,rows,target) or next
            queue = tail.compact_child_nodes
            next unless queue.all? do |n|
              queue.concat(n.compact_child_nodes)
              [Prism::ConstantReadNode,Prism::ArgumentsNode,Prism::KeywordHashNode,Prism::AssocNode,
               Prism::SymbolNode,Prism::IntegerNode,Prism::LocalVariableReadNode].include?(n.class) ||
                (Prism::CallNode === n && !n.block && !n.safe_navigation?)
            end
            deps = [tx,edge]
            normal = [type,"nil"]
          end
          next unless body[0...-1].all? do |guard|
            if (inner = iterator(guard,rows))
              deps << inner
              normal.concat(inner[:exits].filter_map { _1[:type] })
              next true
            end
            next false unless (Prism::IfNode === guard || Prism::UnlessNode === guard) &&
              Prism::LocalVariableReadNode === guard.predicate && guard.statements&.body&.one?
            next false if Prism::IfNode === guard ? guard.subsequent : guard.else_clause
            jump = guard.statements.body.first
            next false unless jump.respond_to?(:arguments) && jump.arguments&.arguments&.one?
            value = jump.arguments.arguments.first
            if Prism::NextNode === jump
              if polymorphic && Prism::LocalVariableReadNode === value && fn.parameters&.requireds&.one? &&
                  fn.parameters.requireds.first.name == value.name && value.depth == 1
                parameter = value.name
                normal << "Result"
                deps << {offset:jump.location.start_offset,via:"next",param:parameter}
                next true
              end
              arm = {Prism::TrueNode=>"true",Prism::FalseNode=>"false",Prism::SymbolNode=>"::Symbol",
                     Prism::IntegerNode=>"::Integer",Prism::NilNode=>"nil"}[value.class] or next false
              normal << arm
              deps << {offset:jump.location.start_offset,via:"next",type:arm}
            elsif Prism::CallNode === jump && !jump.receiver && !jump.block &&
                value.slice == "ActiveRecord::Rollback" && (raised = match(jump,rows,"::Kernel#raise"))
              deps << raised.merge(via:"rollback")
            else
              false
            end
          end
        end
        if parameter && deps.any? { _1[:via] == "next" }
          next unless deps.take_while { _1[:param] != parameter }.none? { _1[:exits] }
        end
        heap = parameter ? HeapFrame.obligation(deps) : nil
        additions[fn.name] = {heap:,write:,parameter:,normal:normal.uniq,deps:,round:,boot:,source:Digest::SHA256.hexdigest(text),
          status: :conditional,requires:"ordinary transaction and adapter, complete dispatch, no intervening replacement"}
      end
      break if additions.empty?
      known.merge!(additions)
    end
    known
  end
end
