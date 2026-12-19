# frozen_string_literal: true
require "prism"
require "digest"

# Boot probes are supplied, never evaluated from source inside the solver.
module RelationExits
  module_function
  def param(block)
    return unless Prism::BlockNode === block && Prism::BlockParametersNode === block.parameters
    ps = block.parameters.parameters
    return unless ps && ps.compact_child_nodes.one? && Prism::RequiredParameterNode === ps.compact_child_nodes.first
    ps.compact_child_nodes.first.name
  end

  def transfers?(node)
    node.breadth_first_search do |n|
      [:break_node,:return_node,:next_node,:redo_node,:retry_node,:yield_node,
       :rescue_modifier_node,:forwarding_arguments_node,:super_node,:forwarding_super_node].include?(n.type)
    end
  end

  def preserves?(call)
    arg = param(call.block) or return
    b = call.block.body
    return unless Prism::StatementsNode === b
    last = b.body.last
    return unless Prism::LocalVariableReadNode === last && last.name == arg
    b.body.take(b.body.size-1).all? do |stmt|
      Prism::CallNode === stmt && stmt.attribute_write? && !stmt.block &&
        Prism::LocalVariableReadNode === stmt.receiver && stmt.receiver.name == arg &&
        !stmt.breadth_first_search { _1.type.to_s.start_with?("local_variable_") && !(_1.is_a?(Prism::LocalVariableReadNode)) }
    end
  end

  def filtered(owner,call)
    return unless param(call.block)
    body = call.block.body
    return unless Prism::BeginNode === body && !body.else_clause && !body.ensure_clause
    rescue_arm = body.rescue_clause
    return unless rescue_arm && !rescue_arm.subsequent && !rescue_arm.reference &&
      rescue_arm.exceptions.all? { [Prism::ConstantPathNode,Prism::ConstantReadNode].include?(_1.class) } &&
      rescue_arm.statements&.body&.one? && Prism::NilNode === rescue_arm.statements.body.first
    return unless body.statements&.body&.one?
    make = body.statements.body.first
    return unless Prism::CallNode === make && !make.block && !make.safe_navigation? &&
      (!make.receiver || Prism::SelfNode === make.receiver) && make.arguments&.arguments&.one?
    attrs = make.arguments.arguments.first
    return unless Prism::KeywordHashNode === attrs && attrs.elements.all? { Prism::AssocNode === _1 }
    target = {create!:ActiveRecord::Persistence::ClassMethods,find_or_create_by!:ActiveRecord::Querying}[make.name]
    return unless target && owner.method(make.name).owner == target
    {normal:"::#{owner.name}",method:make.name,target:target.name,
     dropped:["nil","false"],rescue:rescue_arm.exceptions.map(&:slice),exceptional:"other exceptions propagate"}
  end

  def solve(source,models,probes,file,constructor:nil)
    ast = Prism.parse(source)
    return {} unless ast.success?
    results = {}
    ast.value.statements.body.grep(Prism::ClassNode).each do |host|
      owner = models.find { _1.name == host.constant_path.slice }
      next unless owner && owner < ActiveRecord::Base && Prism::StatementsNode === host.body
      host.body.body.grep(Prism::DefNode).each do |fn|
        next unless Prism::SelfNode === fn.receiver && Prism::StatementsNode === fn.body
        ps = fn.parameters
        next unless ps && ps.compact_child_nodes == ps.requireds && ps.requireds.all?(Prism::RequiredParameterNode)
        next unless owner.respond_to?(fn.name) && owner.method(fn.name).source_location == [file,fn.location.start_line]
        call = fn.body.body.last
        next unless Prism::CallNode === call && call.receiver && !call.arguments && !call.safe_navigation?
        next if transfers?(fn.body)
        composed = constructor&.analyze(owner,host,fn,call,file)
        case call.name
        when :map
          select = call.receiver
          if composed
            origin = call.receiver
          else
            next unless Prism::CallNode === select && select.name == :select && select.receiver &&
              !select.arguments && !select.safe_navigation? && param(select.block) && preserves?(call)
            origin = select.receiver
          end
        when :filter_map
          origin = call.receiver
        else next
        end
        collection = probes[origin.slice]
        next unless ActiveRecord::Relation === collection && collection.method(:each).owner == ActiveRecord::Delegation
        item = "::#{collection.model.name}"
        if composed
          next unless collection.method(:map).owner == Enumerable
          effect = composed
        elsif call.name == :map
          next unless collection.method(:select).owner == ActiveRecord::QueryMethods && Array.instance_method(:map).owner == Array
          effect = {normal:item,method: :select,target:"ActiveRecord::QueryMethods",tail:"same block input"}
        else
          next unless collection.method(:filter_map).owner == Enumerable
          effect = filtered(owner,call) or next
        end
        return {} if results.key?(fn.name)
        results[fn.name] = effect.merge(owner:owner.name,source:Digest::SHA256.hexdigest(source),
          input:origin.slice,element:item,line:fn.location.start_line,op:call.name,
          rbs:"def self.#{fn.name}: (#{fn.parameters.requireds.map { "untyped #{_1.name}" }.join(", ")}) -> ::Array[#{effect[:normal]}]",
          version:ActiveRecord.version.to_s,assumes:"Stable probe model, standard scope, each and API targets, no overriding or control transfer")
      end
    end
    results
  end
end
