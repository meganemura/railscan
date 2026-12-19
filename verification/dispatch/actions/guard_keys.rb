require "json"
require "fileutils"
prefix = ARGV.fetch(0)
src = prefix+"-permission"
dest = prefix+"-guarded"
FileUtils.mkdir_p(dest)
FileUtils.cp_r(src+"/.",dest)
proofs = JSON.parse(File.read(prefix+"-keys.json"))
bad,good = proofs.partition { |p| p["destinations"].any? { _1["missing"].any? } }
models = ->(rows) { rows.flat_map { _1["destinations"].map { |d| d["model"] } }.uniq }
raise unless (models.call(bad) & models.call(good)).empty?
ledger = JSON.parse(File.read(prefix+"-permission.json"))["ledger"]
ledger.each do |model,_,file,line|
  next unless models.call(bad).include?(model)
  path = "#{dest}/#{file}"
  text = File.read(path)
  raise unless text.sub!(line,"")
  File.write(path,text)
end
bad.each do |proof|
  file = proof["file"]
  path = "#{dest}/#{file}"
  src_lines = File.readlines(path)
  base = File.readlines("#{prefix}-retained/#{file}")
  n = src_lines.index { _1.include?("def #{proof['name']}:") }
  src_lines[n] = base.fetch(n)
  File.write(path,src_lines.join)
end
p [good.size,bad.size]
