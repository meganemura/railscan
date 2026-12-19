# frozen_string_literal: true
require_relative "tail_origins"
require_relative "reuse_sources"

module PersistenceOrigins
  module_function

  def contracts(path)
    JSON.parse(File.read(path)).fetch("contracts").filter_map do |r|
      next unless r.fetch("name").start_with?("activerecord/record_persistence:")
      member = r["typed"].first
      next if member["partial"] || member["owner"] != "%{model}"
      type = member.fetch("type").split(" -> ").last
      next unless %w[true? bool? bool].include?(type)
      [member.fetch("name").to_sym,{type:,member:,assumed:r.fetch("assumed"),
        digest:Digest::SHA256.hexdigest(JSON.generate(r))}]
    end.to_h
  end

  def origin(node,row,models)
    owner,kind = row[:key]
    if !node || Prism::SelfNode === node
      return unless kind == :instance && models.include?(owner)
      return {model:owner,via: :self}
    end
    if Prism::LocalVariableReadNode === node && node.depth.zero?
      write = ReuseSources.single_write(row[:fn],node.name) or return
      return unless write.location.end_offset <= node.location.start_offset
      read = node.location.start_offset
      node = write.value
    end
    return unless Prism::CallNode === node && !node.safe_navigation? && !node.block
    target = node.receiver
    if node.name == :first_or_initialize
      return unless RecordReuse.plain?(target,:where) && target.arguments
      target = target.receiver
    elsif !%i[new find_or_initialize_by].include?(node.name)
      return
    end
    model = if Prism::ConstantReadNode === target
      target.name.to_s
    elsif !target && kind == :singleton
      owner
    end
    return unless models.include?(model)
    {model:,via:node.name,source:NormalTailGraph.site(row,node),read:}
  end

  def candidate(row,api,models)
    body = row[:fn].body
    return unless Prism::StatementsNode === body
    call = body.body.last
    return unless Prism::CallNode === call && !call.block && !call.safe_navigation?
    contract = api[call.name] or return
    receiver = origin(call.receiver,row,models) or return
    {site:NormalTailGraph.site(row,call),contract:,receiver:}
  end

  def solve(row,api,models,dispatch,blocks:false)
    item = candidate(row,api,models) or return
    edge = dispatch[item[:site]]
    return unless edge && edge[:item] == item && edge[:complete] == true && edge[:dependencies]&.any?
    fn = row[:fn]
    nodes = [fn]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    return if nodes.any? { |n| !n.equal?(fn) && %i[begin_node lambda_node def_node
      yield_node break_node rescue_modifier_node].include?(n.type) }
    nested = nodes.grep(Prism::BlockNode)
    return if nested.any? && (!blocks || nested.any? { |block| block.breadth_first_search { |n| Prism::ReturnNode === n } })
    types = [item[:contract][:type].delete_suffix("?")]
    types << "nil" if item[:contract][:type].end_with?("?")
    returns = nodes.grep(Prism::ReturnNode).map do |ret|
      args = ret.arguments&.arguments || []
      return unless args.size <= 1
      value = args.empty? ? "nil" : TailOrigins.value(args.first)
      return unless value
      types << value
      [ret.location.start_offset,value]
    end
    types.uniq!
    RBS::Parser.parse_type(types.join(" | "),require_eof:true)
    row.except(:fn).merge(blocks:nested.map { _1.location.start_offset },edge:,types:,returns:,verified:false)
  end
end
