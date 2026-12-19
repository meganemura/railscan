require "json"
require "rbs"
require "fileutils"
out,saved,run = ARGV
prefix = "#{out}/#{File.basename(saved)}-full"
base = "#{saved}/full/sig/sigfactory"
dest = "#{prefix}-permission"
FileUtils.mkdir_p(dest)
FileUtils.cp_r("#{prefix}-retained/.",dest)
status = "(::ActionController::Parameters & ::_AllowedParameters)"
file = "action_controller/parameters.rbs"
text = File.read("#{base}/#{file}")
raise unless text.sub!(/^(  def permitted\?: .* -> )untyped$/,'\1bool')
text << "\ninterface ::_AllowedParameters\n  def permitted?: () -> true\nend\n"
FileUtils.mkdir_p("#{dest}/action_controller")
File.write("#{dest}/#{file}",text)
held = JSON.parse(File.read("#{prefix}-held.json"))
entries = JSON.parse(File.read("#{prefix}-combined.json"))["changes"].to_h
restored = []
held.each do |file,name|
  next unless entries.fetch([file,name]) == "::ActionController::Parameters"
  path = "#{dest}/#{file}"
  src = File.read(path)
  raise unless src.sub!(/^(  (?:private )?def #{Regexp.escape(name)}: .* -> )untyped$/,'\1'+status)
  File.write(path,src)
  restored << [file,name]
end
changes = JSON.parse(File.read("#{run}/changes.json"))["added"]
files = JSON.parse(File.read("#{run}/after.json"))["files"]
requests = changes.filter_map do |path,start,code,_|
  next unless code == "Ruby::UnresolvedOverloading"
  call = files.find { _1["path"] == path }["calls"].find { _1["start"] == start }
  name = call.fetch("method_name")
  raise unless %w[create create! new assign_attributes update].include?(name)
  receiver = call.fetch("receiver_type")
  model = receiver.scan(/::[A-Z]\w*/).uniq
  raise unless model.one?
  [model.first,(receiver.start_with?("singleton(") ? "self." : "")+name]
end.uniq
ledger = []
Dir.glob("*.rbs",base:base).each do |file|
  lines = File.readlines("#{base}/#{file}")
  owner = nil
  member = nil
  output = []
  lines.each do |line|
    owner = line.split[1] if line.start_with?("class ","interface ","module ")
    member = $1 if line =~ /^  def (\S+): /
    output << line
    next unless requests.include?([owner,member]) && line.include?("| (::Hash[::String, untyped] attributes)")
    replacement = line.sub("::Hash[::String, untyped]",status)
    output << replacement
    ledger << [owner,member,file,replacement]
  end
  next if output == lines
  raise if File.exist?("#{dest}/#{file}")
  RBS::Parser.parse_signature(output.join)
  File.write("#{dest}/#{file}",output.join)
end
raise [requests,ledger].inspect unless ledger.size == requests.size
File.write("#{prefix}-permission.json",JSON.pretty_generate({restored:,ledger:,accepted:false}))
p [restored.size,ledger.size]
