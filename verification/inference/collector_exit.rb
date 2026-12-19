# frozen_string_literal: true
require_relative "joined_exit"

module CollectorExit
  module_function

  def handlers(call)
    return unless Prism::CallNode === call && call.name == :respond_to && !call.receiver && !call.arguments
    b = call.block
    return unless Prism::BlockNode === b && Prism::StatementsNode === b.body
    p = b.parameters&.parameters
    return unless p && p.compact_child_nodes.one? && Prism::RequiredParameterNode === p.requireds.first
    return if b.body.breadth_first_search { |n| %i[return_node break_node next_node redo_node retry_node yield_node].include?(n.type) }
    result = {}
    b.body.body.each do |arm|
      return unless Prism::CallNode === arm && !arm.arguments && !arm.safe_navigation? &&
        Prism::LocalVariableReadNode === arm.receiver && arm.receiver.name == p.requireds.first.name &&
        arm.receiver.depth.zero? && !result.key?(arm.name) && %i[html json md turbo_stream rss xml text].include?(arm.name)
      if arm.block
        h = arm.block
        return unless Prism::BlockNode === h && !h.parameters && Prism::StatementsNode === h.body
        result[arm.name] = UniformExit.leaves(h.body)
      else
        result[arm.name] = [nil]
      end
    end
    result unless result.empty?
  end

  def derive(builder,owners,fn,known = {},allow_plain:false,assignment:nil)
    paths = UniformExit.paths(fn) or return
    arms = []
    parts = []
    paths.each do |path|
      group = handlers(path)
      arms << {line:path.location.start_line,formats:group.keys} if group
      (group || {direct:[path]}).each do |fmt,nodes|
        nodes.each do |node|
          if (literal = ExitSlice.literal(node))
            parts << {format:fmt,result:literal}
          else
            if assignment && Prism::CallNode === node && node.attribute_write?
              proof = assignment.call(owners,fn,node) or return
              parts << proof.merge(format:fmt)
              next
            end
            site = UniformExit.shape(node) or return
            if (callee = known[node.name])
              decls = owners.map { FormatProof.read(builder,_1,node.name) }
              return unless decls.all? do |group|
                group.one? && group.first[:declared] == owners.first &&
                  UniformContract.covers?(group.first.fetch(:signature),site)
              end
              parts << {format:fmt,helper:node.name,site:,declarations:decls,
                digest:callee.fetch(:source),types:callee.fetch(:types)}
              next
            end
            proof = UniformContract.derive(builder,owners,{send:node.name,sites:[site]})
            return unless proof && proof[:status] == :conditional
            parts << proof.merge(format:fmt)
          end
        end
      end
    end
    return if parts.empty? || (!allow_plain && arms.empty? && parts.none? { _1[:helper] })
    types = parts.flat_map { _1[:types] || [_1.fetch(:result)] }.uniq.sort
    {status: :conditional,result:types.one? ? types.first : "(#{types.join(' | ')})",
     types:,parts:,arms:,source:Digest::SHA256.hexdigest(fn.slice),
     premises:"standard Rails collector, distinct registered formats, no variants, bare arm returns nil, unmatched raises, complete runtime dispatch including lexical helper bodies and no redefinition"}
  rescue KeyError, RBS::BaseError
    nil
  end

  def solve(builder,owner,methods,allow_plain:false,assignment:nil)
    candidates = methods.reject(&:receiver).group_by(&:name).select { |_,defs| defs.one? }
    known = {}
    loop do
      previous = known.dup
      candidates.each do |name,defs|
        next if previous.key?(name)
        row = derive(builder,[owner],defs.first,previous,allow_plain:,assignment:)
        known[name] = row if row
      end
      break if previous.size == known.size
    end
    known
  end
end
