# frozen_string_literal: true
require "json"
require "digest"

# Check only explicit ledger edges. An opaque root is a premise, not proof.
module EvidenceOrder
  module_function

  def dependencies(row)
    o = row.fetch("origin")
    fields = o["fields"].is_a?(Hash) ? o["fields"] : {}
    deps = [o["dependency"],fields["dep"]]
    Array(fields["dependencies"]).each { deps << _1.fetch("key") }
    Array(o["edges"]).grep(Hash).each do |edge|
      deps << edge["dispatch"]
      deps << edge["key"] if o["ivar"] && row.fetch("key").first.end_with?("::HelperMethods")
      Array(edge["dependencies"]).each { deps << _1.fetch("dep") }
    end
    if fields["source"].is_a?(Hash)
      Array(fields["source"].dig("call","method_decls")).each do |decl|
        owner,name = decl.delete_prefix("::").split("#",2)
        raise "unknown dispatch" unless name
        deps << [owner,"instance",name]
      end
    end
    deps.compact.uniq
  end

  def snapshot(data)
    boot = data.fetch("boot")
    # An added caller can change a closed input even outside the edited files.
    sources = data.fetch("sources")
    raise "missing source manifest" unless sources.is_a?(Hash) && !sources.empty?
    epoch = Digest::SHA256.hexdigest(JSON.generate(sources.sort))
    entries = data.fetch("evidence")
    index = entries.to_h do |row|
      key = row.fetch("key")
      raise "mixed boot" unless row.fetch("boot") == boot
      [key,{id:Digest::SHA256.hexdigest(JSON.generate([boot,epoch,row])),needs:dependencies(row)}]
    end
    raise "duplicate key" unless entries.size == index.size
    index
  end

  def replay(old, current)
    # A changed candidate must be proved again even when its type text agrees.
    active = old.select { |key,rule| current[key] == rule }
    order = {}
    loop do
      before = order.size
      active.each do |key,rule|
        next if order.key?(key) || !rule[:needs].all? { order.key?(_1) }
        order[key] = {head:rule[:id],needs:rule[:needs].map { order.fetch(_1)[:head] }}
      end
      break if order.size == before
    end
    {trace:order.values,held:old.keys - order.keys}
  end
end

if $PROGRAM_NAME == __FILE__
  previous,current = ARGV.map { EvidenceOrder.snapshot(JSON.parse(File.read(_1))) }
  puts JSON.generate(EvidenceOrder.replay(previous,current))
end
