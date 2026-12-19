require_relative "owner_anchor"
require_relative "owner_join"
require "tmpdir"
module ActiveRecord
  class Base; end
end
module Rails
  def self.application = self
  def self.eager_load! = nil
  def self.version = "fixture"
  def self.root = @root
end
Dir.mktmpdir do |tmp|
  Rails.instance_variable_set(:@root,tmp)
  Dir.mkdir("#{tmp}/app")
  Dir.mkdir("#{tmp}/app/models")
  path="app/models/probe.rb"
  file="#{tmp}/#{path}"
  File.write(file,<<~CODE)
    class Probe
      def self.run(x) = x
      def run(x) = x
      alias copy run
    end
    class Sibling
      def self.run(x) = x
    end
  CODE
  load file
  script=ARGV.fetch(0)
  ARGV.replace(["#{tmp}/owners"])
  load script
  owners=JSON.parse(File.read(ARGV.first))
  snap=-> { JSON.parse(JSON.generate({checks:OwnerAnchor.capture(owners)})) }
  row=->(owner,single,name,line) { {"key"=>["::"+owner,single,name],"visibility"=>"public","sha"=>Digest::SHA256.file(file).hexdigest,"path"=>path,"line"=>line} }
  check=->(expected,r) { actual=OwnerJoin.reason(r,owners,snap.call); raise [expected,actual].inspect unless actual==expected }
  single=row.call("Probe",true,"run",2)
  sibling=row.call("Sibling",true,"run",7)
  instance=row.call("Probe",false,"run",3)
  check.call("snapshot match",single)
  check.call("snapshot match",instance)
  check.call("alias",row.call("Probe",false,"copy",3))
  check.call("source",single.merge("line"=>8))
  check.call("source",single.merge("sha"=>"other"))
  Probe.private_class_method(:run)
  check.call("visibility",single)
  Probe.public_class_method(:run)
  Probe.singleton_class.prepend(Module.new { def run(x) = super })
  check.call("displaced",single)
  check.call("snapshot match",instance)
  old=Object.send(:remove_const,:Probe)
  Object.const_set(:Probe,Class.new)
  check.call("unresolved or stale constant",instance)
  check.call("snapshot match",sibling)
  raise unless old.name=="Probe"
  puts "same-name instance/singleton, alias, line, hash, visibility, prepend, reload and unaffected sibling OK"
end
