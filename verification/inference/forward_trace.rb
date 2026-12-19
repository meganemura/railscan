require "sigfactory"
require "json"
require "digest"
run,base,out = ARGV
rows = JSON.parse(File.read(base))
files = rows.fetch("failed").keys
raise if files.empty?
sources = JSON.parse(File.read(File.join(run,"sources.json")))
files.each { |f| raise unless Digest::SHA256.file(File.join(run,f)).hexdigest==sources[f] }
events = []
probe = TracePoint.new(:raise) do |event|
  next unless event.method_id==:type_hash && event.binding.local_variable_defined?(:elem)
  node = event.binding.local_variable_get(:elem)
  next unless node.respond_to?(:type)
  loc = node.loc.expression
  events << [loc.source_buffer.name.to_s,loc.line,loc.column,node.type,event.raised_exception.class.name,event.lineno]
end
project = Sigfactory::Project.new(File.expand_path(run))
project.send(:load)
trial = probe.enable { project.call_files(files) }
raise unless trial==rows["files"].select { files.include?(_1["path"]) }.sort_by { files.index(_1["path"]) }
raise unless project.failed==rows["failed"]
File.write(out,JSON.pretty_generate({base:Digest::SHA256.file(base).hexdigest,events:,failed:project.failed}))
p events
