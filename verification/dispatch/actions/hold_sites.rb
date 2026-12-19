require "json"
require "fileutils"
out,saved,check = ARGV
prefix = "#{out}/#{File.basename(saved)}-full"
effects = JSON.parse(File.read("#{check}/changes.json"))
after = JSON.parse(File.read("#{check}/after.json"))["files"]
suspects = effects["added"].flat_map do |path,start,code,_|
  next [] unless code == "Ruby::UnresolvedOverloading"
  after.find { _1["path"] == path }.fetch("calls").select do |c|
    c["start"]["line"] == start["line"] && c["return_type"] == "::ActionController::Parameters"
  end.flat_map { _1.fetch("method_decls") }
end.uniq
# Withhold a newly typed helper if the checker cannot track its
# nullable result through the caller's correlated early return.
nullable = effects["added"].filter_map do |path,loc,code,header|
  next unless code == "Ruby::NoMethod" && header.include?(" | nil)")
  calls = after.find { _1["path"] == path }.fetch("calls")
  type = header.split("`")[1]
  matches = calls.select { |c| c["return_type"] == type && c["start"]["line"] < loc["line"] }
  matches.flat_map { _1["method_decls"] }.uniq
end.flatten.uniq
rows = JSON.parse(File.read(prefix+".json"))
changed = JSON.parse(File.read(prefix+"-combined.json"))["changes"]
held = []
changed.group_by { _1.first.first }.each do |file,group|
  src = File.read("#{prefix}-combined/#{file}")
  base = File.read("#{saved}/full/sig/sigfactory/#{file}")
  lines = src.lines
  old = base.lines
  group.each do |(_,name),type|
    r = rows.find { _1["file"] == file && _1["name"] == name }
    key = "#{r['owner']}##{name}"
    next unless (suspects.include?(key) && type == "::ActionController::Parameters") || nullable.include?(key)
    i = lines.index { _1.include?("def #{name}:") }
    raise unless old.fetch(i).end_with?(" -> untyped\n")
    lines[i] = old[i]
    held << [file,name]
  end
  path = "#{prefix}-retained/#{file}"
  FileUtils.mkdir_p(File.dirname(path))
  File.write(path,lines.join)
end
p [changed.size,held.size,changed.size-held.size]
File.write(prefix+"-held.json",JSON.pretty_generate(held))
