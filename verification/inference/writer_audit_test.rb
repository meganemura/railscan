# frozen_string_literal: true
# Check missing slots, interface copies, withdrawal and changed inputs.
require "tmpdir"
require "fileutils"
require_relative "writer_audit"
Dir.mktmpdir do |root|
  dirs = %w[off on restored].map do |phase|
    dir = File.join(root,phase)
    FileUtils.mkdir_p(File.join(dir,"sig/sigfactory"))
    FileUtils.mkdir_p(File.join(dir,".sigfactory"))
    methods = %w[item= absent=].map { |name| {name:, singleton:false, parameters:[["req"]], attribute_writer:true} }
    File.write(File.join(dir,".sigfactory/facts.json"),JSON.generate(namespaces:[{name:"Parcel",defined_methods:methods}]))
    sig = phase == "on" ? "[Value] (Value) ?{ (?) -> untyped } -> Value" : "(untyped) ?{ (?) -> untyped } -> untyped"
    File.write(File.join(dir,"sig/sigfactory/parcel.rbs"),"class ::Parcel\n  def item=: #{sig}\nend\ninterface ::Parcel::_Record\n  def item=: #{sig}\nend\n")
    dir
  end
  result = WriterAudit.check(*dirs)
  raise result.inspect unless result[:counts] == {"identity"=>1,"missing_or_multiple"=>1} &&
    result[:additional_changes] == [["Parcel::_Record","instance","item="]]
  begin
    WriterAudit.check(dirs.first,dirs.last,dirs[1])
    raise "missed restoration"
  rescue RuntimeError => e
    raise unless e.message == "withdrawal mismatch"
  end
  File.write(File.join(dirs[1],".sigfactory/facts.json"),"{}")
  begin
    WriterAudit.check(*dirs)
    raise "missed boot drift"
  rescue RuntimeError => e
    raise unless e.message == "boot drift"
  end
  puts "audit ok"
end
