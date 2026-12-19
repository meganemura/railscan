# frozen_string_literal: true
require_relative "concern_links"
require_relative "result_graph"
require_relative "guard_nil"
require_relative "call_shape"
require_relative "parameter_projection"
require_relative "identity_exit"

module ConcernScc
  module_function

  def element_call(node,arg)
    Prism::CallNode === node && !node.arguments && !node.block && !node.safe_navigation? &&
      Prism::LocalVariableReadNode === node.receiver && node.receiver.name == arg && node.receiver.depth.zero?
  end

  def element_contract(klass,node,boot,contracts)
    hits = contracts.select { _1[:host] == klass.name && _1[:name] == node.name }
    return unless hits.one? && klass.public_method_defined?(node.name)
    hit = hits.first
    return unless klass.descendants.all? { |sub| sub.public_method_defined?(node.name) && sub.instance_method(node.name).owner == klass.instance_method(node.name).owner }
    impl = klass.instance_method(node.name)
    return unless hit[:boot] == boot && hit[:hold] == [] && hit[:dependencies]&.any? &&
      hit[:owner] == impl.owner.name && impl.source_location && hit[:location] == impl.source_location &&
      hit[:arity] == 0 && impl.arity == 0 && %w[bool ::String ::Integer ::String? ::Integer?].include?(hit[:type])
    {range:[node.location.start_offset,node.location.end_offset],contract:hit}
  end

  def collection_exit(host,stmt,boot,contracts)

    return unless Prism::CallNode === stmt && stmt.name == :each && !stmt.arguments
    read = stmt.receiver
    return unless Prism::CallNode === read && !read.receiver && !read.arguments && !read.block
    block = stmt.block
    return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters
    args = block.parameters.parameters&.compact_child_nodes
    return unless args&.one? && Prism::RequiredParameterNode === args.first
    return unless Prism::StatementsNode === block.body && block.body.body.one?
    guard = block.body.body.first
    return unless Prism::IfNode === guard && !guard.subsequent && guard.statements&.body&.one?
    arg = args.first.name
    test = guard.predicate
    return unless element_call(test,arg) || (Prism::LocalVariableReadNode === test && test.name == arg && test.depth.zero?)
    ret = guard.statements.body.first
    return unless Prism::ReturnNode === ret && ret.arguments&.arguments&.one?
    value = ret.arguments.arguments.first
    return unless element_call(value,arg) || (Prism::LocalVariableReadNode === value && value.name == arg && value.depth.zero?)
    ref = host.reflect_on_association(read.name)
    return unless ref && ref.macro == :has_many && !ref.polymorphic? && host <= ref.active_record
    return unless host.instance_method(read.name).owner.equal?(ref.active_record.generated_association_methods)
    return unless ref.klass.name && ref.klass < ActiveRecord::Base
    predicate = element_contract(ref.klass,test,boot,contracts) if Prism::CallNode === test
    if Prism::CallNode === value
      projection = element_contract(ref.klass,value,boot,contracts)
    end
    element = "::#{ref.klass.name}"
    {type:Prism::CallNode === value ? projection&.dig(:contract,:type) : element,element:,predicate:,projection:,
      argument:[args.first.location.start_offset,args.first.location.end_offset],
      value:[value.location.start_offset,value.location.end_offset],
      test:[test.location.start_offset,test.location.end_offset],reader:read.name,owner:ref.active_record.name,block_arg:arg,
      site:stmt.location.start_offset,exit:ret.location.start_offset,requires:"ordinary CollectionProxy#each yields associated records, stable projection dispatch including subclasses"}
  end

  def terms(fn,host,edges,boot,contracts)

    return unless CallShape.shape(fn) && Prism::StatementsNode === fn.body
    tail = fn.body.body.last
    return unless tail
    exits = []
    blocks = {}
    fn.body.body[0...-1].each do |stmt|
      if (edge = collection_exit(host,stmt,boot,contracts))
        edges << edge
        blocks[stmt.block.location.start_offset] = edge
      end
    end
    unsupported = fn.body.breadth_first_search do |node|
      if Prism::BlockNode === node && !blocks.key?(node.location.start_offset)
        # A yielded block may run with a different self (instance_exec).
        return if node.breadth_first_search do |child|
          next false unless Prism::ReturnNode === child && child.arguments
          !%i[nil_node integer_node string_node].include?(child.arguments.arguments.first.type)
        end
      end
      if Prism::ReturnNode === node
        args = node.arguments&.arguments
        exits << (blocks.values.find { _1[:exit] == node.location.start_offset } || (args ? args.first : node))
        args && !args.one?
      else
        %i[lambda_node begin_node def_node yield_node rescue_modifier_node].include?(node.type)
      end
    end
    return if unsupported
    exits << tail unless Prism::ReturnNode === tail
    exits
  end

  def solve(mod,nodes,hosts,boot:,closed:,unnamed:,contracts:[],raises:{})
    defs = nodes.reject(&:receiver).group_by(&:name)
    identities = defs.filter_map do |id,group|
      fn = group.first
      next unless group.one? && id != :initialize && Prism::StatementsNode === fn.body && fn.body.body.one?
      next unless IdentityExit.exits(fn) && hosts.all? { |h| h.public_method_defined?(id) && h.instance_method(id).owner.equal?(mod) }
      id
    end
    forwarding = {}
    loop do
      previous = identities.size
      defs.each do |id,group|
        next if identities.include?(id) || !group.one? || id == :initialize
        fn = group.first
        next unless CallShape.shape(fn) == [1,0,[],[]] && Prism::StatementsNode === fn.body && fn.body.body.one?
        send = fn.body.body.first
        next unless Prism::CallNode === send && !send.receiver && !send.block && send.arguments&.arguments&.one?
        next unless identities.include?(send.name) && IdentityExit.same?(send.arguments.arguments.first,fn.parameters.requireds.first.name)
        next unless hosts.all? { |h| h.public_method_defined?(id) && h.instance_method(id).owner.equal?(mod) }
        forwarding[id] = [send.name,send.location.start_offset,Digest::SHA256.hexdigest(defs[send.name].first.slice)]
        identities << id
      end
      break if identities.size == previous
    end
    projections = {}
    loop do
      previous = projections.size
      defs.each do |id,group|
        next unless group.one? && id != :initialize && !identities.include?(id) && !projections.key?(id)
        next unless hosts.all? { |h| h.public_method_defined?(id) && h.instance_method(id).owner.equal?(mod) }
        plan = ParameterProjection.derive(group.first,projections)
        projections[id] = plan if plan
      end
      break if projections.size == previous
    end
    graph = {}
    digests = {}
    proof = {}
    hosts.each do |host|
      defs.each do |name,group|
        key = [host.name,name]
        eq = graph[key] = Inference::Equation.new([],[],[])
        fn = group.first
        edges,exits = [],[]
        digest = digests[fn] ||= Digest::SHA256.hexdigest(fn.location.source_lines.join)
        proof[key] = {digest:,offset:fn.location.start_offset,source:Digest::SHA256.hexdigest(fn.slice),edges:,exits:}
        unless group.one? && host.name && host < ActiveRecord::Base && host.public_method_defined?(name) &&
            host.instance_method(name).owner.equal?(mod) && (arms = terms(fn,host,edges,boot,contracts))
          eq.gaps << [:definition,key]
          next
        end
        if host.private_method_defined?(:raise) && host.instance_method(:raise).owner.equal?(Kernel) &&
            (guard = GuardNil.derive(fn,boot:,raises:raises.fetch(key,{})))
          eq.values << "nil"
          exits << guard
          next
        end
        if (plan = projections[name])
          eq.values.concat(plan[:arms] ? %w[Left Right] : ["Input"])
          eq.values << "nil" if plan[:optional]
          eq.values << plan[:extra] if plan[:extra]
          exits << [:projection,plan]
          next
        end
        if identities.include?(name)
          eq.values << "Input"
          exits << (forwarding[name] ? [:forward,*forwarding[name]] : [:identity,IdentityExit.exits(fn)])
          next
        end
        arms.each do |node|
          if Hash === node
            unless node[:type]
              eq.gaps << [:projection,key,node[:value]]
              next
            end
            eq.values << node.fetch(:type).delete_suffix("?")
            eq.values << "nil" if node.fetch(:type).end_with?("?")
          elsif Prism::CallNode === node && !node.receiver && defs.key?(node.name)
            unless CallShape.accepts?(CallShape.shape(defs.fetch(node.name).first),node)
              eq.gaps << [:arity,key,node.location.start_offset]
              next
            end
            if (plan = projections[node.name])
              type = ParameterProjection.bind(plan,node)
              type ? eq.values.concat(Array(type)) : eq.gaps << [:unknown_argument,key,node.location.start_offset]
              edges << [:project,node.name,plan,node.location.start_offset,Digest::SHA256.hexdigest(defs[node.name].first.slice)]
              next
            end
            if identities.include?(node.name)
              arg = node.arguments.arguments.first
              case arg
              when Prism::StringNode then eq.values << "::String"
              when Prism::IntegerNode then eq.values << "::Integer"
              when Prism::NilNode then eq.values << "nil"
              else
                eq.gaps << [:unknown_argument,key,arg.location.start_offset]
              end
              edges << [:instantiate,node.name,proof.fetch([host.name,node.name],{})[:source] ||
                Digest::SHA256.hexdigest(defs[node.name].first.slice),node.location.start_offset,arg.location.start_offset]
              next
            end
            eq.dependencies << [host.name,node.name]
            edges << [mod.name,node.name,:helper,node.location.start_offset,node.location.end_offset]
          elsif Prism::CallNode === node && !node.receiver && !node.arguments && !node.block &&
              contracts.any? { _1[:host] == host.name && _1[:name] == node.name }
            candidates = contracts.select { _1[:host] == host.name && _1[:name] == node.name }
            contract = candidates.first
            impl = host.instance_method(node.name) if host.public_method_defined?(node.name)
            if candidates.one? && impl && contract[:boot] == boot && contract[:owner] == impl.owner.name &&
                contract[:location] == impl.source_location && contract[:dependencies]&.any? &&
                contract[:hold] == [] && contract[:arity] == 0 && impl.arity == 0 &&
                %w[bool ::String ::Integer ::String? ::Integer?].include?(contract[:type])
              value = contract[:type]
              eq.values << value.delete_suffix("?")
              eq.values << "nil" if value.end_with?("?")
              edges << [:contract,node.location.start_offset,node.location.end_offset,contract]
            else
              eq.gaps << [:contract,key,node.location.start_offset]
            end
          elsif Prism::IntegerNode === node || Prism::StringNode === node
            eq.values << (Prism::IntegerNode === node ? "::Integer" : "::String")
            exits << [:literal,node.type,node.location.start_offset]
          elsif Prism::NilNode === node || (Prism::ReturnNode === node && !node.arguments)
            eq.values << "nil"
          elsif (seed = ConcernLinks.walk(node,host,edges,exits))
            eq.values.concat(seed.first.map { "::#{_1.name}" })
            eq.values << "nil" if seed.last
          else
            eq.gaps << [:unknown,key,node.location.start_offset]
          end
        end
      end
    end
    answers = Inference::ResultGraph.new(graph).solve
    rbs = {}
    if boot && closed && unnamed == 0 && !hosts.empty? && hosts.map(&:name).uniq.size == hosts.size
      defs.each_key do |name|
        rows = hosts.map { answers.fetch([_1.name,name]) }
        next unless rows.all?(&:settled?)
        types = rows.flat_map { _1.values.to_a }.uniq.sort
        signature = "def #{name}: (#{CallShape.arguments(CallShape.shape(defs.fetch(name).first))}) -> (#{types.join(' | ')})"
        signature = "def #{name}: [Input] (Input) -> Input" if identities.include?(name)
        signature = projections[name][:signature] if projections.key?(name)
        RBS::Parser.parse_signature("module #{mod.name}\n#{signature}\nend")
        rbs[name] = signature
      end
    end
    {boot:,closed:,unnamed:,proof:,graph:,answers:,rbs:,verified:false,
      requires:"complete host closure, matching loaded definitions and stable ordinary dispatch, AR readers, normal returns only; termination unknown"}
  end
end
