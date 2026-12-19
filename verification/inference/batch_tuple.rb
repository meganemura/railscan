# frozen_string_literal: true
require_relative "batch_fold"

module BatchTuple
  module_function

  def project(call,record)
    return unless Prism::CallNode === call && call.name == :values_at && call.safe_navigation? && !call.block
    keys = call.arguments&.arguments
    return unless keys && keys.any? && keys.all? { Prism::SymbolNode === _1 }
    type = RBS::Parser.parse_type(record)
    return unless RBS::Types::Optional === type && RBS::Types::Record === type.type
    fields = type.type.fields
    slots = keys.map do |key|
      value = fields[key.unescaped.to_sym] or return
      value.to_s
    end
    tuple = "[#{slots.join(", ")}]?"
    RBS::Parser.parse_type(tuple)
    # Multiple assignment pads all destinations with nil on the nil arm.
    {result:tuple,slots:slots.map { _1.end_with?("?") ? _1 : "#{_1}?" },
      keys:keys.map(&:unescaped),offset:call.message_loc.start_offset}
  end

  def derive(fn,owner,lookups,rows,boot)
    return unless Prism::SelfNode === fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    call = fn.body.body.first
    return unless Prism::CallNode === call
    read = call.receiver
    return unless CountRegion.ordinary?(read) && !read.receiver && !read.arguments
    proof = lookups[read.name] or return
    return unless boot && proof[:boot] == boot
    edge = TxNormal.match(read,rows,"::#{owner}.#{read.name}") or return
    hits = rows.select { _1[:line] == call.message_loc.start_line && _1[:name].to_s == "values_at" }
    return unless hits.one? && hits.first[:kind].to_s == "typed" && hits.first[:reached] == ["::Hash#values_at"]
    tuple = project(call,proof[:result]) or return
    tuple.merge(proof:,edge:,target:"::Hash#values_at",sha:Digest::SHA256.hexdigest(fn.slice),
      verified:false,requires:"exact fresh record, ordinary Hash#values_at and no mutation through aliases")
  end

  def component(fn,producer,tuple,owner,rows)
    return unless Prism::SelfNode === fn.receiver && !fn.parameters && Prism::StatementsNode === fn.body && fn.body.body.one?
    op = fn.body.body.first
    return unless Prism::CallNode === op && op.safe_navigation? && !op.arguments && !op.block && [:first,:last].include?(op.name)
    call = op.receiver
    return unless CountRegion.ordinary?(call) && !call.receiver && !call.arguments && call.name == producer.name
    return unless Digest::SHA256.hexdigest(producer.slice) == tuple[:sha]
    edge = TxNormal.match(call,rows,"::#{owner}.#{producer.name}") or return
    {result:tuple[:slots].fetch(op.name == :first ? 0 : -1),tuple:,edge:,verified:false,
      requires:"fresh Array from Hash#values_at, standard zero-argument Array##{op.name} on non-nil arm"}
  end
end
