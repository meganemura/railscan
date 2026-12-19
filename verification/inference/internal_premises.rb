# frozen_string_literal: true
require "rbs"
require_relative "evidence_order"

# A declaration used during analysis can be backed by a rule intentionally
# omitted from the public overlay. Keep it in the replay graph only.
module InternalPremises
  module_function

  def graph(public_data,internal_data)
    raise "different inputs" unless public_data.values_at("boot","sources") == internal_data.values_at("boot","sources")
    public_rows = public_data.fetch("evidence")
    internal_rows = internal_data.fetch("evidence")
    visible = EvidenceOrder.snapshot(public_data)
    hidden = EvidenceOrder.snapshot(internal_data)
    rows = internal_rows.to_h { [_1.fetch("key"),_1] }
    public_rows.each do |row|
      key = row.fetch("key")
      raise "conflicting premise" if rows.key?(key) && rows[key] != row
      rows[key] = row
    end
    graph = hidden.merge(visible)
    public_rows.each do |row|
      obs = row.fetch("origin")["observation"]
      next unless obs.is_a?(Hash) && obs.key?("sites") && obs["sites"].is_a?(Array)
      refs = obs["sites"].flat_map { |site| site.fetch("receiver") }.map do |decl|
        key = [decl.fetch("declared").delete_prefix("::"),"instance",decl.fetch("name")]
        target = rows[key]
        result = decl.fetch("result")
        if target && RBS::Parser.parse_method_type(target.fetch("after").strip.sub(/\A(?:private )?def [^:]+: /,"")).type.return_type.to_s != result
          raise "stale declaration #{key.inspect}"
        end
        key
      end
      rule = graph.fetch(row.fetch("key"))
      rule[:needs] = (rule[:needs]+refs).uniq
      rule[:id] = Digest::SHA256.hexdigest(JSON.generate([rule[:id],rule[:needs]]))
    end
    wanted = visible.keys.dup
    wanted.each do |key|
      graph.fetch(key)[:needs].each { |dep| wanted << dep if graph.key?(dep) && !wanted.include?(dep) }
    end
    [graph.slice(*wanted),visible.keys]
  end

  def replay(old,current,visible)
    result = EvidenceOrder.replay(old,current)
    result.merge(public_held:result[:held] & visible,internal:old.keys - visible)
  end
end

if $PROGRAM_NAME == __FILE__
  data,extra = ARGV.map { JSON.parse(File.read(_1)) }
  graph,visible = InternalPremises.graph(data,extra)
  result = InternalPremises.replay(graph,graph,visible)
  raise "unresolved" unless result[:held].empty?
  p [visible.size,graph.size]
  result[:internal].each do |key|
    p [key,InternalPremises.replay(graph,graph.except(key),visible)[:public_held]]
  end
end
