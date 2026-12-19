require "tmpdir"
require "prism"
require "json"
require_relative "inputs238"
src=Inputs238.read(ARGV.fetch(0),"verify230").first
path="app/models/concerns/email_blocklist_validation.rb"
d,copy=Prism.parse(src.fetch(path)).value.statements.body.first.body.body.last(2)
Dir.mktmpdir do |dir|
  scope=Module.new
  job=Class.new
  storage=File.join(dir,"domains")
  job.const_set(:STORAGE_PATH,storage)
  scope.const_set(:FetchEmailBlocklistJob,job)
  scope.module_eval(d.slice+"\n"+copy.slice,path,d.location.start_line)
  host=Class.new{include scope}.new
  m=d.name
  raise unless scope.private_instance_methods(false).include?(m) && scope.method(m).owner==scope.singleton_class
  raise unless scope.public_send(m,"u@a")==false
  File.write(storage,"a\nb\n")
  raise unless scope.public_send(m,"u@A")==true && host.send(m,"u@c")==false
  scope.module_eval{define_method(m){|_|42}}
  raise unless host.send(m,"u@a")==42 && scope.public_send(m,"u@a")==true
  scope.module_eval{module_function m}
  raise unless scope.public_send(m,"u@a")==42
end
# An empty field list has no first element even if the input was a String.
line="-A PREROUTING -s  -j DROP"
parts=line.delete_prefix("-A PREROUTING -s ").delete_suffix(" -j DROP").split(" -m comment --comment ")
raise unless parts.first.nil?
puts "copy, recopy, missing file and empty split passed"
