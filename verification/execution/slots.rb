require "json"
require "digest"
require "fileutils"
require "open3"
require_relative "dispatch"

module Slots
  def self.key(row)
    side = row.fetch("singleton")
    raise "bad side" unless [true,false].include?(side)
    [row.fetch("owner").delete_prefix("::"),side,row.fetch("name")]
  end

  def self.location(row)
    [row.fetch("file"),row.fetch("line")]
  end

  def self.witnesses(rows)
    active = rows.select { |r| r["ir"] }
    input = active.map { |r| JSON.generate(r["ir"])+"\n" }.join
    out,ok = Open3.capture2("lean","--run","Witness.lean",stdin_data: input)
    raise out unless ok.success? && out.lines.size == active.size
    active.zip(out.lines).each { |r,l| r["synthetic"] = JSON.parse(l) }
  end

  def self.join(rows, slots, cuts: [])
    definitions = rows.group_by { |r| key(r) }
    counts = slots.map { |s| [*key(s),s.fetch("slot")] }.tally
    slots.map do |s|
      k = key(s)
      slot = s.fetch("slot")
      type = s.fetch("type")
      raise "empty type" unless type.is_a?(String) && !type.empty?
      defs = definitions.fetch(k,[])
      hold = []
      hold << "ambiguous_slot" if counts.fetch([*k,slot]) != 1
      hold << "absent" if type == "-"
      hold << "constructor_void" if k.last == "initialize" && slot == "return" && type == "void"
      hold << "untyped" if type.match?(/\buntyped\b/)
      hold << "missing_body" if defs.empty?
      hold << "ambiguous_body" if defs.size > 1
      row = defs.first if defs.size == 1
      deps = %w[S-STAGE B-SRC B-ENV]
      index = nil
      if row
        deps << "B-OWNER"
        if s.fetch("file").start_with?("app/") && s.fetch("file").end_with?(".rb")
          hold << "location" unless location(row) == location(s)
        end
        hold << "source_hash" if s["source_sha"] && s["source_sha"] != row["sha"]
        unless slot == "return"
          indices = row["params"].each_index.select { |i| row["params"][i][1] == slot }
          hold << "parameter" unless indices.size == 1
          index = indices.first
        end
        hold << "parameter_shape" if row["params"].any? { |kind,_| kind == "unsupported" }
        hold << "unsupported" unless row["ir"]
        deps += %w[B-CORE B-EXC]
        deps << "B-SEND" unless Array(row["sites"]).empty?
        deps << "B-BLOCK" if row["ir"].to_json.match?(/"op":"(each|transaction|map|mapSymbol|select|filter|reject|tap|sendBlock|safeBlock|any[?]|then|find)"/)
        if slot == "return" && k.last == "to_param" && type.delete_prefix("::") == "String"
          hold << "nullable_review"
        end
      end
      hold << "withdrawn" unless (deps & cuts).empty?
      item = {signature: s, param_index: index, deps: deps, hold: hold, lower: defs.size == 1 && !!row&.dig("ir")}
      if row
        item[:definition] = row.slice("file","sha","line","start","stop","owner","singleton","name","params","sites")
      end
      if hold.empty?
        item[:ir] = row.fetch("ir")
        item[:synthetic] = row["synthetic"]
        item[:bindings] = row["bindings"] if row.key?("bindings")
      end
      item
    end
  end

  def self.run(directory,input,sha,output)
    raise "stage digest" unless Digest::SHA256.file(input).hexdigest == sha
    rows = JSON.parse(File.read(File.join(directory,"rows.json")))
    witnesses(rows)
    if ENV.key?("LEDGER")
      file = ENV.fetch("LEDGER")
      raise "ledger digest" unless Digest::SHA256.file(file).hexdigest == ENV.fetch("LEDGER_SHA")
      resolver = Dispatch.new(ENV.fetch("APP"),JSON.parse(File.read(file)),JSON.parse(ENV.fetch("EVENTS")))
      rows.each do |r|
        r["bindings"] = Array(r["sites"]).filter_map { |site| resolver.resolve(r,site) }
      end
    end
    stages = JSON.parse(File.read(input))
    raise "no stages" unless stages.is_a?(Hash) && !stages.empty?
    FileUtils.mkdir_p(output)
    raise "use fresh output" unless Dir.glob("stage-*.json",base: output).empty?
    stages.each_with_index do |(name,slots),i|
      raise "empty stage" unless slots.is_a?(Array) && !slots.empty?
      items = join(rows,slots,cuts: ENV.fetch("CUT","").split(","))
      candidates = items.select { |item| item[:hold].empty? }
      summary = {stage: name, sha256: sha, slots: items.size, lower: items.count { |item| item[:lower] },
                 candidates: candidates.size, synthetic: candidates.count { |item| item[:synthetic] },
                 holds: items.flat_map { |item| item[:hold] }.tally}
      File.write(File.join(output,"stage-#{i}.json"),JSON.generate({summary: summary,items: items}))
      puts JSON.generate(summary)
    end
  end
end

Slots.run(*ARGV) if $PROGRAM_NAME == __FILE__
