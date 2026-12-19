require "json"
require "digest"
rows,ledger = ARGV
data = File.binread(ledger)
raise unless Digest::SHA256.hexdigest(data) == "e1dc2e1bb8e8b92aba53c1c4633b906b44a3a098abf4761cfa9601826a46349f"
models = JSON.parse(File.read(rows)).select { |r| r["area"] == "models" }
raise unless data.lines.size == 286 && models.size == 286
counts = Hash.new(0)
shape = Hash.new(0)
proofs = JSON.parse(File.read(ARGV.fetch(2))).values.flatten
raise unless proofs.size == 24
owners = Hash.new(0)
data.each_line do |line|
  status,loc,key = line.split
  file,num = loc.split(":")
  hit = models.select { |r| r["file"] == "app/models/#{file}" && r["line"] == Integer(num) && key.end_with?("#"+r["name"],"."+r["name"]) }
  raise loc unless hit.one?
  r = hit.first
  models.delete(r)
  expected = r["owner"] + (r["singleton"] ? "." : "#") + r["name"]
  owners[key == expected ? "exact" : "withheld"] += 1
  if r["ir"] && key == expected
    if proofs.any? { |w| w == r.slice(*w.keys) }
      shape["witness:"+status] += 1
    end
    body = r["ir"]["node"]
    if body["op"] == "seq" && body["xs"].one? && body["xs"][0]["node"]["op"] == "call"
      shape["single_call:"+status] += 1
    end
  end
  counts[[status,r["ir"] ? "lowered" : "blocked",key == expected ? "exact" : "withheld"].join("/")] += 1
end
raise unless models.empty?
puts JSON.generate([counts,owners,shape])
