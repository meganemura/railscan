require "json"
require "digest"
require "rbs"
require "fileutils"
out,saved = ARGV
prefix = "#{out}/#{File.basename(saved)}-full"
base = "#{saved}/full/sig/sigfactory"
log = JSON.parse(File.read(prefix+".json"))
expected = log.select { _1["status"] == "add" }.to_h { |r| [r.values_at("file","name"),r.fetch("proposed")] }
parts = [prefix]
%w[gate relations].each do |name|
  next unless File.exist?("#{prefix}-#{name}.json")
  part = "#{prefix}-#{name}"
  parts << part
  JSON.parse(File.read(part+".json"))["added"].each do |r|
    key = r.values_at("file","name")
    raise if expected.key?(key) || !log.any? { _1.values_at("file","name") == key && _1["status"] == "unknown" }
    expected[key] = (r["proof"] || r["plan"]).fetch("type")
  end
end
files = parts.flat_map { Dir.glob("**/*.rbs",base:_1) }.uniq
seen = []
ledger = files.sort.map do |file|
  src = File.read("#{base}/#{file}")
  current = parts.reverse.map { "#{_1}/#{file}" }.find { File.file?(_1) }
  next_src = File.read(current)
  RBS::Parser.parse_signature(next_src)
  raise unless src.lines.size == next_src.lines.size
  src.lines.zip(next_src.lines).each do |a,b|
    next if a == b
    name = a[/^  (?:private )?def (\S+): /,1]
    key = [file,name]
    raise unless a.end_with?(" -> untyped\n") && a.delete_suffix("untyped\n")+"("+expected.fetch(key)+")\n" == b
    seen << key
  end
  dest = "#{prefix}-combined/#{file}"
  FileUtils.mkdir_p(File.dirname(dest))
  File.write(dest,next_src)
  [file,Digest::SHA256.hexdigest(src),Digest::SHA256.hexdigest(next_src)]
end
raise unless seen.sort == expected.keys.sort
p [log.size,log.count { _1["status"]=="existing" },seen.size,files.size]
File.write(prefix+"-combined.json",JSON.pretty_generate({ledger:,changes:expected.to_a,accepted:false}))
