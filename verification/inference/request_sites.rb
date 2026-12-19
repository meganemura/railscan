# frozen_string_literal: true
require_relative "request_conversion"
require_relative "setter_bridge"
require_relative "setter_input"

module RequestSites
  module_function

  # Only branches reaching the following statement participate in the join.
  def join(controller,fn,stmt,domain)
    return {} unless Prism::ElseNode === stmt.subsequent
    arms = [stmt.statements,stmt.subsequent.statements]
    bindings = arms.filter_map do |arm|
      return {} unless arm&.body&.one?
      node = arm.body.first
      next if Prism::ReturnNode === node
      return {} unless Prism::LocalVariableWriteNode === node
      seed = RequestConversion.conversion(controller,fn,node.value,domain)
      return {} unless seed
      [node.name,seed.merge(local:node.location.start_offset)]
    end
    return {} unless bindings.map(&:first).uniq.one?
    seeds = bindings.map(&:last)
    type = seeds.any? { _1[:type] == "::String?" } ? "::String?" : "::String"
    {bindings.first.first=>{type:,arms:seeds,branch:stmt.location.start_offset,
      exits:arms.map { _1.body.first.type },source:Digest::SHA256.hexdigest(fn.slice),verified:false}}
  end

  # A per-call instantiation only. Never close the writer's caller set.
  def derive(controller,source,path,domain,boot,ledger,writers,core)
    return [] unless boot && boot == ledger["boot"]
    rows = ledger.fetch("rows").select { _1["site"].first == path }
    return [] unless rows.all? { _1["site"][1] == Digest::SHA256.hexdigest(source) }
    tree = Prism.parse(source)
    return [] unless tree.success?
    tree.value.statements.body.grep(Prism::ClassNode).flat_map do |cl|
      next [] unless cl.constant_path.slice == controller.name && Prism::StatementsNode === cl.body
      cl.body.body.grep(Prism::DefNode).flat_map do |fn|
        next [] if fn.receiver || !(Prism::StatementsNode === fn.body)
        locals = {}
        fn.body.body.filter_map do |stmt|
          if Prism::IfNode === stmt
            locals = join(controller,fn,stmt,domain)
            next
          end
          if Prism::LocalVariableWriteNode === stmt
            seed = RequestConversion.conversion(controller,fn,stmt.value,domain)
            locals.clear
            locals[stmt.name] = seed.merge(local:stmt.location.start_offset) if seed
            next
          end
          previous = locals
          locals = {}
          next unless Prism::CallNode === stmt && stmt.attribute_write? && !stmt.safe_navigation? &&
            !stmt.block && stmt.arguments&.arguments&.one? &&
            [Prism::LocalVariableReadNode,Prism::InstanceVariableReadNode,Prism::SelfNode].include?(stmt.receiver.class)
          rhs = stmt.arguments.arguments.first
          seed = Prism::LocalVariableReadNode === rhs ? previous[rhs.name] : RequestConversion.conversion(controller,fn,rhs,domain)
          next unless seed
          targets = writers.keys.select { _1.end_with?("##{stmt.name}") && SetterBridge.match(rows,stmt,_1) }
          next unless targets.one?
          target = targets.first
          writer = writers.fetch(target)
          next unless writer.name == stmt.name && (bound = SetterInput.derive(writer,core))
          {boot:,controller:controller.name,caller:fn.name,target:,edge:SetterBridge.match(rows,stmt,target),
            seed:,bound:,argument:seed[:type],assignment:seed[:type],verified:false,
            requires:"writer body and dispatch from same boot, String and nil satisfy _ToS, normal execution at site"}
        end
      end
    end
  end
end
