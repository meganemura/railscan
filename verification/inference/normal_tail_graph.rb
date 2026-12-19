# frozen_string_literal: true
require "prism"
require "digest"
require "rbs"

module NormalTailGraph
  module_function

  def index(sources)
    rows = Hash.new { |h,k| h[k] = [] }
    sources.each do |path,src|
      tree = Prism.parse(src)
      raise path unless tree.success?
      tree.value.statements.body.each do |owner|
        next unless (Prism::ClassNode === owner || Prism::ModuleNode === owner) && owner.body
        owner.body.body.grep(Prism::DefNode).each do |fn|
          next if fn.receiver && !fn.receiver.is_a?(Prism::SelfNode)
          key = [owner.constant_path.slice,fn.receiver ? :singleton : :instance,fn.name]
          rows[key] << {key:,fn:,path:,digest:Digest::SHA256.hexdigest(src)}
        end
      end
    end
    rows.select { |_,v| v.one? }.transform_values(&:first)
  end

  def site(row,call)
    [row[:path],row[:digest],call.location.start_offset,call.location.end_offset,call.name]
  end

  def tail(row)
    fn = row[:fn]
    return unless Prism::StatementsNode === fn.body
    return if fn.breadth_first_search do |node|
      !node.equal?(fn) && %i[return_node break_node begin_node lambda_node block_node def_node
        yield_node rescue_modifier_node].include?(node.type)
    end
    fn.body.body.last
  end

  # Rebuild the least solution. Missing targets and unseeded cycles
  # cannot produce an answer. A dispatch premise is site-specific.
  def solve(rows,dispatch,seeds:{})
    known = seeds.select { |k,v| rows[k] && rows[k][:digest] == v[:digest] && v[:key] == k }
    dependents = Hash.new { |h,k| h[k] = [] }
    pending = {}
    rows.each do |key,row|
      next if known.key?(key)
      node = tail(row)
      origin = row.except(:fn).merge(verified:false)
      case node
      when Prism::TrueNode, Prism::FalseNode, Prism::NilNode
        known[key] = origin.merge(types:[node.slice],literal:node.location.start_offset)
      when Prism::CallNode
        next if node.safe_navigation? || node.attribute_write?
        id = site(row,node)
        edge = dispatch[id]
        next unless edge && edge[:complete] == true && edge[:dependencies]&.any?
        targets = edge[:targets]
        next unless targets&.any? && targets.all? { |t| rows.key?(t) && t.last == node.name }
        pending[key] = origin.merge(site:id,edge:)
        targets.uniq.each { |target| dependents[target] << key }
      end
    end
    queue = known.keys
    queue.each do |target|
      dependents[target].each do |key|
        next if known.key?(key)
        proof = pending.fetch(key)
        inputs = proof[:edge][:targets].map { known[_1] }
        next if inputs.any?(&:nil?)
        types = inputs.flat_map { _1[:types] }.uniq
        known[key] = proof.merge(types:)
        queue << key
      end
    end
    known
  end
end
