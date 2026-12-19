require "json"
require "digest"

dir = ARGV.fetch(0)
stages = Dir.glob("stage-*.json",base: dir).sort_by { |p| p[/\d+/].to_i }
abort "no stages" if stages.empty?
previous = []
index = {}
all_lower = [%w[stage tsv_line stage_sha owner singleton name slot type place file sha start stop parameter_index hold].join("\t")]
File.open(File.join(dir,"candidates.tsv"),"w") do |out|
  out.puts %w[stage tsv_line stage_sha owner singleton name slot type place file sha start stop parameter_index ir_sha256 synthetic].join("\t")
  stages.each do |path|
    data = JSON.parse(File.read(File.join(dir,path)))
    stage = data.fetch("summary").fetch("stage")
    rows = data.fetch("items")
    lower = rows.select { |r| r["lower"] }
    lower.each do |r|
      s = r.fetch("signature")
      d = r.fetch("definition")
      all_lower << [stage,s["tsv_line"],s["stage_sha"],*s.values_at("owner","singleton","name","slot","type","place"),
                    *d.values_at("file","sha","start","stop"),r["param_index"],r.fetch("hold").join(",")].join("\t")
    end
    typed = rows.reject do |r|
      s = r.fetch("signature")
      %w[untyped -].include?(s["type"]) || (s["name"] == "initialize" && s["slot"] == "return" && s["type"] == "void")
    end
    ready = rows.select { |r| r["hold"].empty? }
    ids = ready.map do |r|
      s = r.fetch("signature")
      d = r.fetch("definition")
      key = s.values_at("owner","singleton","name","slot")
      out.puts [stage,s["tsv_line"],s["stage_sha"],*key,s["type"],s["place"],*d.values_at("file","sha","start","stop"),
                r["param_index"],Digest::SHA256.hexdigest(JSON.generate(r.fetch("ir"))),!!r["synthetic"]].join("\t")
      key
    end
    index[stage] = {
      lower: lower.map { |r| r.dig("signature","tsv_line") },
      candidate: ready.map { |r| r.dig("signature","tsv_line") },
      witness: ready.filter_map { |r| r.dig("signature","tsv_line") if r["synthetic"] }
    }
    ret = ready.count { |r| r.dig("signature","slot") == "return" }
    puts JSON.generate({stage: stage,rows: rows.size,lower: lower.size,typed: typed.size,
      typed_lower: typed.count { |r| r["lower"] },candidates: ready.size,returns: ret,params: ready.size-ret,
      synthetic: ready.count { |r| r["synthetic"] },added: (ids-previous).size,lost: (previous-ids).size,
      typed_holds: typed.flat_map { |r| r["hold"] }.tally})
    previous = ids
  end
end
File.write(File.join(dir,"lines.json"),JSON.generate(index))
File.write(File.join(dir,"lower.tsv"),all_lower.join("\n")+"\n")
