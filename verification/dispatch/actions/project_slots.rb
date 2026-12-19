require "rbs"
require "digest"
require "json"

# Reconcile one saved run only. Do not write synthetic decisions into results.
class ProjectSlots
  def self.run(derived, dir, audit)
    paths = [derived, "#{dir}/full/facts.json", "#{dir}/full/results.json", audit]
    hashes = paths.map { Digest::SHA256.file(_1).hexdigest }
    raise "Derived version" unless hashes.first == "57b1615d67349f151f2db4576fc8905169dc685a933f1a6f8ef72bb9272da134"
    require File.expand_path(derived)
    facts, results, ledger = paths.drop(1).map { JSON.parse(File.read(_1)) }
    raise "boot" unless ledger.fetch("boot") == hashes[1] && ledger.fetch("verified") == false
    base = Derived.slots(facts, results)
    raise "boot collision" unless base.size == facts.fetch("namespaces").sum { _1.fetch("defined_methods").size }
    methods = results.fetch("methods").group_by { _1.values_at("owner","singleton","name") }
    params = results.fetch("parameters").group_by { _1.values_at("owner","method","parameter") }
    raise "duplicate decision" unless [methods,params].all? { |group| group.values.all?(&:one?) }
    after = Marshal.load(Marshal.dump(base))
    seen = {}
    rows = ledger.fetch("records").flat_map do |r|
      path, sha, _, owner, name = r.fetch("key")
      raise "source" unless facts.dig("inputs","files",path) == sha
      key = [owner, {"instance"=>false,"singleton"=>true}.fetch(r.fetch("kind")), name]
      raise "ambiguous definition" if seen[key]
      seen[key] = true
      rec = after.fetch(key)
      slots = r.fetch("slots")
      raise "return" unless slots.first["role"] == "return"
      names = slots.drop(1).reject { _1["role"] == "block_parameter_node" }.filter_map { _1["parameter"] }
      raise "parameters" unless names == rec["params"].keys
      slots.map.with_index do |s,i|
        param = s["parameter"]
        map, field = i.zero? ? [rec,"result"] : [rec["params"],param]
        raise "slot index" unless s.fetch("slot") == i
        if map.key?(field)
          decision = i.zero? ? methods[key] : params[[owner,name,param]]
          if !i.zero? && decision && base.dig([owner,!key[1],name],"params")&.key?(param)
            raise "instance and singleton share parameter"
          end
          raw = decision&.first&.fetch("type") || "untyped"
          parse = ->(str) { RBS::Parser.parse_type(str, require_eof: true) }
          raise "decision drift #{key} #{param}" unless parse.call(raw) == parse.call(s.fetch("original"))
        end
        status = if !map.key?(field)
          "outside"
        elsif map[field]
          s["state"] == "conditional" ? "overlap" : "counted"
        elsif s["state"] == "conditional"
          map[field] = true
          "gain"
        else
          "held"
        end
        {key:, slot:i, parameter:param, status:, original:s["original"], type:s["type"], state:s["state"]}
      end
    end
    raise "denominator" unless rows.size == ledger.fetch("slots") && seen.size == ledger.fetch("definitions")
    {hashes:, verified:false, base:Derived.summary(base), projected:Derived.summary(after),
     counts:rows.map { [_1[:status],_1[:slot].zero? ? "return" : "parameter"].join("/") }.tally, rows:}
  end
end

if $PROGRAM_NAME == __FILE__
  report = ProjectSlots.run(*ARGV.take(3))
  File.write(ARGV.fetch(3), JSON.pretty_generate(report))
  puts JSON.generate(report.except(:rows,:hashes))
end
