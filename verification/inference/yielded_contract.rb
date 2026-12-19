# frozen_string_literal: true
require_relative "schema_pairs"

module YieldedContract
  module_function

  def normal(fn)
    return unless Prism::StatementsNode === fn.body
    return if fn.breadth_first_search { |n| %i[return_node break_node next_node redo_node retry_node
      rescue_modifier_node begin_node lambda_node].include?(n.type) }
    fn.body.body.last
  end

  def cache_contract
    {type:"bool?",api:"ActiveSupport::Cache::Store#write",version:"8.1.4.1",
      reference:"activesupport/lib/active_support/cache.rb:634-639",
      requires:"Rails.cache bound to standard store satisfying public write contract, exact dispatch"}
  end

  def solve(rows,api)
    seeds = {}
    pending = {}
    rows.each do |key,row|
      next unless key[1] == :singleton
      call = normal(row[:fn])
      next unless Prism::CallNode === call && !call.safe_navigation? && !call.attribute_write?
      site = NormalTailGraph.site(row,call)
      if !call.block && call.receiver&.slice == "Rails.cache" && api[call.name]
        contract = api.fetch(call.name)
        seeds[key] = row.except(:fn).merge(site:,contract:,types:[contract[:type]],verified:false)
      elsif Prism::BlockNode === call.block && !call.receiver
        dest = [key.first,:singleton,call.name]
        next unless rows[dest]
        pending[key] = {site:,dest:,block:call.block.location.start_offset,
          requires:"ordinary singleton dispatch with no override or nonlocal block escape"}
      end
    end
    known = seeds.dup
    loop do
      old = known.size
      pending.each do |key,edge|
        next if known.key?(key)
        source = known[edge[:dest]] or next
        known[key] = rows.fetch(key).except(:fn).merge(edge:,types:source[:types],source:,verified:false)
      end
      break if old == known.size
    end
    known
  end
end
