# frozen_string_literal: true
require_relative "normalized_count"
require_relative "lazy_reader"
require_relative "integer_join"
require_relative "context_input"
require_relative "callback_context"
require_relative "concern_context"
module ParameterUnion
  module_function

  PARAMS = "::ActionController::Parameters"
  def permit(row,positions)
    owner,kind,name = row[:key]
    return unless kind == :instance && [["untyped"],[PARAMS]].include?(row[:types])
    body = row[:node].body
    return unless Prism::StatementsNode === body && body.body.one?
    call = body.body.first
    return unless Prism::CallNode === call && call.name == :permit && !call.safe_navigation? && !call.block &&
      call.arguments&.arguments&.all? { Prism::SymbolNode === _1 }
    recv = call.receiver
    return unless Prism::CallNode === recv && recv.name == :params && !recv.receiver && !recv.arguments && !recv.block
    return unless ArrayReader.reached?(positions,row[:path],recv,"::ActionController::StrongParameters#params") &&
      ArrayReader.reached?(positions,row[:path],call,"#{PARAMS}#permit")
    {source:row.values_at(:key,:sha,:path,:site),keys:call.arguments.arguments.map(&:unescaped),decl:"#{owner}##{name}"}
  end

  def source(rows,positions,call,target,helpers,models=[],spaces={})
    return unless call.kind == "typed" && call.reached == ["#{target}.new"] && !call.spread
    candidates = rows.select { _1[:path] == call.path && _1[:site].first <= call.line && _1[:node].location.end_line >= call.line }
    return unless candidates.one?
    row = candidates.first
    nodes = [row[:node]]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    news = nodes.grep(Prism::CallNode).select { _1.name == :new && _1.location.start_line == call.line }
    return unless news.one? && ArrayReader.reached?(positions,row[:path],news.first,"#{target}.new")
    arg = news.first.arguments&.arguments&.first
    shape = if Prism::HashNode === arg && arg.elements.any? && arg.elements.all? { |e| Prism::AssocNode === e &&
        Prism::SymbolNode === e.key && Prism::IntegerNode === e.value }
      {literal:arg.elements.map { _1.key.unescaped },site:arg.location.start_offset,source:row.values_at(:key,:path,:sha)}
    elsif Prism::CallNode === arg && !arg.receiver && !arg.arguments && !arg.block
      helper = helpers[[row[:key].first,:instance,arg.name]]
      helper if helper && ArrayReader.reached?(positions,row[:path],arg,helper[:decl])
    end
    return shape unless shape && ENV["CONTEXT_INPUT"] == "1"
    context = ContextInput.value(news.first,row,positions,models)
    if ENV["CONCERN_CONTEXT"] == "1" && Prism::InstanceVariableReadNode === news.first.arguments.arguments.last
      context = ConcernContext.value(news.first,row,positions,models,rows,spaces)
    elsif ENV["CALLBACK_CONTEXT"] == "1"
      context ||= CallbackContext.value(news.first,row,positions,models,rows)
    end
    shape.merge(context:)
  end

  def solve(rows,positions,calls,spaces,storage,models,boot=nil)
    updates = {}
    evidence = []
    helpers = {}
    rows.each do |row|
      next unless (proof = permit(row,positions))
      helpers[row[:key]] = proof
      owner,_,name = row[:key]
      updates[[owner,:return,name]] = PARAMS if row[:types] == ["untyped"]
      evidence << proof.merge(requires:"standard StrongParameters#params and literal symbol permit on normal exit")
    end
    if ENV["PARAM_COUNTS"] == "1"
      rows.each do |m|
        next unless m[:key][1] == :instance && m[:types] == ["untyped"]
        b = m[:node].body
        next unless Prism::StatementsNode === b && b.body.size >= 3 && Prism::InstanceVariableReadNode === b.body.last
        _,sites,exits = NormalizedCount.classify([m],b.body.last.name,positions,models,boot)
        next if exits.empty?
        updates.merge!(exits)
        evidence << {sites:,source:m.values_at(:path,:sha,:site),requires:"ordinary AR grouped count and Hash normalization on normal return"}
      end
    end
    return [updates,evidence] unless ENV["PARAM_CLOSED"] == "1"
    news = calls.select { _1.name == "new" }
    return [updates,evidence] if news.any? { _1.receiver && !_1.receiver_type.to_s.match?(/\Asingleton\(::[\w:]+\)\z/) }
    rows.each do |row|
      owner,kind,name = row[:key]
      next unless kind == :instance && name == :initialize && row[:types]&.first == "untyped"
      ns = spaces[owner.delete_prefix("::")]
      next unless ns&.one? && ns.first["prepends"] == [] && !ns.first["superclass"] &&
        ns.first["defined_methods"].none? { _1["singleton"] && _1["name"] == "new" }
      formal = row[:node].parameters&.requireds&.first
      next unless Prism::RequiredParameterNode === formal
      incoming = news.select { _1.receiver_type == "singleton(#{owner})" || _1.reached.include?("#{owner}.new") }
      shapes = incoming.map { source(rows,positions,_1,owner,helpers,models,spaces) }
      next unless shapes.all? && shapes.any? { _1[:literal] } && shapes.any? { _1[:keys] }
      if ENV["PARAM_KEYS"] == "1"
        local = rows.select { _1[:key].take(2) == [owner,:instance] }
        nodes = local.map { _1[:node] }
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        body = row[:node].body
        if Prism::StatementsNode === body && !nodes.grep(Prism::CallNode).any? { [:instance_variable_set,:remove_instance_variable].include?(_1.name) }
          body.body.grep(Prism::InstanceVariableWriteNode).each do |write|
            or_node = write.value
            next unless Prism::OrNode === or_node && Prism::IntegerNode === or_node.right
            key = OptionDomain.lookup(or_node.left)
            next unless key && key.first == formal.name && shapes.none? { _1.fetch(:keys,[]).include?(key.last) }
            next unless storage[[owner,:instance,write.name]].empty?
            next if ns.first["defined_methods"].any? { _1["name"] == "#{write.name.to_s.delete_prefix('@')}=" }
            writers = nodes.select { _1.respond_to?(:name) && _1.name == write.name && !(Prism::InstanceVariableReadNode === _1) }
            transient = writers != [write]
            if transient
              next unless ENV["PARAM_COUNTS"] == "1"
              covered,sites,exits = NormalizedCount.classify(local,write.name,positions,models,boot)
              updates.merge!(exits)
              held = writers - covered - [write]
              evidence << {owner:,field:write.name,sites:,held:held.map { _1.location.start_offset },
                requires:"standard AR group/dup/count normal Integer or Hash, standard Hash test and count; no interruption or observable reentry between writes"}
              next unless held.empty?
            end
            prefix = body.body.take_while { !_1.equal?(write) }
            prefix.each { prefix.concat(_1.compact_child_nodes) }
            next if prefix.any? { |n| n.respond_to?(:name) && n.name == formal.name && !(Prism::LocalVariableReadNode === n) }
            next if prefix.grep(Prism::CallNode).any? { |n| Prism::LocalVariableReadNode === n.receiver && n.receiver.name == formal.name && n.name != :[] }
            updates[[owner,:ivar,write.name]] = "(::Integer)?" unless transient
            evidence << {owner:,key:,shapes:,field:write.name,site:write.location.start_offset,
              requires:"stable permit set, absent key reads nil, no alias mutation or unaccounted writes, storage initially nil"}
            local.each do |reader|
              rb = reader[:node].body
              next unless reader[:types] == ["untyped"] && Prism::StatementsNode === rb
              unless rb.body.one?
                next unless ENV["COUNT_LAZY"] == "1" && (lazy = LazyReader.summarize(reader,write.name,local))
                evidence << lazy
              end
              next unless Prism::InstanceVariableReadNode === rb.body.last && rb.body.last.name == write.name
              updates[[owner,:return,reader[:key].last]] = "(::Integer)?"
            end
          end
        end
      end
      ContextInput.solve(row,shapes,local,storage,ns.first,updates,evidence) if ENV["CONTEXT_INPUT"] == "1" && local
      IntegerJoin.solve(local,positions,updates,evidence) if ENV["COUNT_ARITHMETIC"] == "1" && local
      updates[[owner,:constructor,0]] = "#{PARAMS} | ::Hash[::Symbol, ::Integer]"
      evidence << {owner:,shapes:,sites:incoming.map(&:to_h),source:row.values_at(:path,:sha,:site),
        requires:"complete constructor inventory; no extra external, dynamic or inherited calls; ordinary Class.new; fresh literal hashes"}
    end
    [updates,evidence]
  end
end
