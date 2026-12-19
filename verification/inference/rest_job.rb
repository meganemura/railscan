# frozen_string_literal: true
require_relative "rest_exit_closure"
module RestJob
require_relative "saved_delivery"
  module_function

  def solve(flow,calls,bodies,positions,forward:)
    state = {}
    evidence = []
    producers = calls.select { %w[perform perform_now perform_later perform_all_later].include?(_1.name) }
    return [state,[{blocked:"open producer"}]] if producers.any? do |c|
      c.name == "perform_all_later" || !c.receiver_type.to_s.match?(/\Asingleton\(::[\w:]+\)\z/)
    end
    flow.jobs.each do |owner,job|
      row = job[:row]
      rest = row[:node].parameters&.rest
      next unless Prism::RestParameterNode === rest && row[:params].one? && row[:types]&.first == "untyped"
      incoming = producers.select { _1.receiver_type == "singleton(#{owner})" }
      proof = {owner:,rule:job[:rule],chain:job[:chain],source:row.values_at(:path,:sha,:site),
        producers:incoming.map(&:to_h),edges:[],requires:"all producers including historical and external deliveries agree, standard GlobalID and callbacks, no reflective or hidden invokes"}
      evidence << proof
      next unless job[:rule][:identity] && flow.no_task_for?(owner)
      next unless incoming.all? { |c| c.name == "perform_later" && !c.spread && c.keywords.empty? &&
        c.kind == "typed" && c.reached == ["::ActiveJob::Enqueuing::ClassMethods#perform_later"] }
      types = incoming.flat_map do |call|
        if ENV["SAVED_DELIVERY"] == "1" && (origin = SavedDelivery.origin(flow,call,positions))
          (proof[:saved] ||= []) << origin
          [origin[:model]]
        else
          call.arguments.map(&:last)
        end
      end.uniq
      next unless types.size == 1 && flow.models.include?(types.first)
      type = types.first
      state[[owner,:rest,:perform]] = type
      proof[:type] = type
      proof[:public] = "conditional: no additional callers of the delivery methods outside checked paths" if forward
      local = flow.rows.select { _1[:key].take(2) == [owner,:instance] }
      reachable = [:perform]
      reachable.each do |source|
        caller = local.find { _1[:key].last == source }
        next unless caller
        tree = [caller[:node]]
        tree.each { tree.concat(_1.compact_child_nodes) }
        tree.grep(Prism::CallNode).each do |send|
          next if reachable.include?(send.name) || send.receiver || !forward
          reachable << send.name if ArrayReader.reached?(positions,caller[:path],send,"#{owner}##{send.name}")
        end
      end
      local.each do |m|
        name = m[:key].last
        next unless forward && reachable.include?(name) && m[:types] && m[:params].any?
        params = m[:node].parameters
        next unless params.requireds == params.compact_child_nodes && params.requireds.all? { Prism::RequiredParameterNode === _1 }
        next unless m[:params].one? || ENV["REST_SLOTS"] == "1"
        decl = "#{owner}##{name}"
        sends = calls.select { _1.name == name.to_s }
        next if sends.empty? || sends.any? { _1.kind != "typed" || _1.reached.size != 1 }
        edges = sends.select { _1.reached == [decl] }
        next unless edges.any? && edges.all? { |c| !c.spread && c.keywords.empty? && c.arguments.size == m[:params].size }
        sites = positions.select { |(path,a,b,n),k,ds,_| n == name.to_s && (k != "typed" || ds&.include?(decl)) }
        next unless sites.size == edges.size && sites.all? { |_,k,ds,_| k == "typed" && ds == [decl] }
        params.requireds.each_index do |i|
          next unless m[:types][i] == "untyped"
          values = edges.map { _1.arguments[i].last }.uniq
          next unless values.size == 1
          value = values.first
          next unless value == type || (ENV["REST_MODELS"] == "1" && flow.models.include?(value))
          slot = i.zero? ? [owner,:forward,name] : [owner,:positional,[name,i]]
          state[slot] = value
          proof[:edges] << [name,sites,edges.map(&:to_h),i,value]
          if value != type
            proof[:dependencies] ||= positions.select do |(path,_,_,method),kind,decls,_|
              kind == "typed" && local.any? { _1[:path] == path } && decls&.one? &&
                (method == "each" || flow.models.include?(decls.first.split("#").first))
            end
          end
        end
      end
      local.each do |m|
        name = m[:key].last
        next unless m[:types]&.last == "untyped" && (name == :perform || state.key?([owner,:forward,name]))
        hit = bodies.select { _1.owner == owner && !_1.singleton && _1.name == name.to_s && _1.path == m[:path] && _1.line == m[:site].first }
        next unless hit.one? && hit.first.returns.empty?
        result = hit.first.body.to_s
        b = m[:node].body
        if ENV["REST_PERSISTED"] == "1" && name != :perform && Prism::StatementsNode === b && b.body.one?
          n = b.body.first
          if Prism::CallNode === n && n.name == :persisted? && !n.arguments && !n.block && !n.safe_navigation? &&
              Prism::LocalVariableReadNode === n.receiver && n.receiver.name == m[:node].parameters.requireds.first.name &&
              ArrayReader.reached?(positions,m[:path],n,"::ActiveRecord::Persistence#persisted?")
            result = "bool"
            proof[:axiom] = ["ActiveRecord::Persistence#persisted? -> bool",m[:site],m[:sha]]
          end
        end
        next unless ["bool",type,"::Array[#{type}]"].include?(result)
        state[[owner,:return,name]] = result
        (proof[:returns] ||= []) << hit.first.to_h
      end
      if ENV["REST_CLOSURE"] == "1"
        RestExitClosure.propagate(owner,local,positions,state,proof)
        # Keep the same source order as the baseline when a shortcut fires.
        local.each do |m|
          key = [owner,:return,m[:key].last]
          state[key] = state.delete(key) if state.key?(key)
        end
      end
    end
    [state,evidence]
  end
end
