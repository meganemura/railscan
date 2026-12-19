require "json"
require "fileutils"
require "digest"
out,base,target,mode = ARGV
src = "#{out}/#{File.basename(base)}-full"
dest = "#{out}/#{File.basename(target)}-#{mode}"
changes = JSON.parse(File.read(src+"-combined.json"))["changes"].to_h
rows = JSON.parse(File.read("#{out}/#{File.basename(target)}-full.json"))
skip = JSON.parse(File.read(src+"-relations.json"))["added"].select { _1["off"].include?("callbacks") }.map { _1.values_at("file","name") }
edited = []
FileUtils.mkdir_p(dest)
Dir.glob("**/*.rbs",base:src+"-guarded").each do |file|
  old = File.read("#{base}/full/sig/sigfactory/#{file}")
  overlay = File.read("#{src}-guarded/#{file}")
  next if old == overlay
  other = File.read("#{target}/full/sig/sigfactory/#{file}")
  unless changes.keys.any? { _1.first == file }
    raise file unless old == other
    other = overlay
  else
    old.lines.zip(overlay.lines).each do |a,b|
      next if a == b
      name = a[/def (\S+): /,1]
      next if mode == "core" && skip.include?([file,name])
      row = rows.find { _1["file"] == file && _1["name"] == name }
      raise unless row && row["match"]
      next unless row["old"] == "untyped"
      raise file unless other.lines.count(a) == 1 && other.sub!(a,b)
      edited << row.values_at("path","sha","byte","owner","name")
    end
  end
  FileUtils.mkdir_p(File.dirname("#{dest}/#{file}"))
  File.write("#{dest}/#{file}",other)
end
p [mode,edited.size]
File.write(dest+".json",JSON.pretty_generate(edited))
