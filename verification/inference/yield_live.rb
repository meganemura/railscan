# frozen_string_literal: true
# No input RBS for the application. Compare and withdraw in one fixture.
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "gateway_dispatch"
require_relative "gateway_boot"
require_relative "yield_edge"
require_relative "yield_fixture"
(ARGV.first == "scarp" ? Sigfactory::ScarpProject : Sigfactory::Project).prepend(YieldEdge)
$stdout.sync = true
Dir.mktmpdir do |dir|
  Shop.copy(dir,database:true)
  File.write(File.join(dir,Sigfactory::Init::CONFIG),"\nSigfactory.types_from_bodies = true\n",mode:"a")
  program = YieldFixture.program
  File.write(File.join(dir,"app/models/session_probe.rb"),program)
  GatewayDispatch.install(dir,extra:ENV["PREFIX_CASES"] ? %w[visit name with_key fallthrough] : %w[visit name])
  path = File.join(dir,".sigfactory/facts.json")
  log = File.join(dir,"relations.jsonl")
  signatures = []
  diagnostics = []
  arms = [false,true,false].map do |enabled|
    if enabled
      facts = Sigfactory::Facts.load(path)
      table = GatewayBoot.table(facts,Shop.declarations,direct_lookup:GatewayDispatch.read(dir))
      Thread.current[:yield_context] = [table.coverage,log,Digest::SHA256.file(path).hexdigest]
    else
      Thread.current[:yield_context] = nil
    end
    FileUtils.rm_f(File.join(dir,Sigfactory::Workspace::RESULTS))
    status,out,err = Shop.sigfactory(dir,"rbs")
    raise [out,err].inspect unless status.zero?
    signatures << File.read(File.join(dir, "sig/sigfactory/session_probe.rbs"))
    text = File.readlines(File.join(dir,"sig/sigfactory/session_probe.rbs")).grep(/def |@saved|@key/)
    if ENV["CHANGED"] == "receiver"
      child = File.join(dir,"sig/sigfactory/child_probe.rbs")
      text += File.readlines(child).grep(/def name/).map { "child " + _1 } if File.file?(child)
    end
    record = {boot:Digest::SHA256.file(path).hexdigest,text:}
    if ENV["CHECK_FROZEN"]
      status,report,err = Shop.sigfactory(dir,"check","--frozen")
      raise [status,err].inspect unless [0,1].include?(status) && err.match?(/\d+ diagnostics?/)
      raise "boot changed" unless Digest::SHA256.file(path).hexdigest == record[:boot]
      diagnostics << [status,report,err]
      puts "diagnostics #{err.strip} #{Digest::SHA256.hexdigest(report)}"
    end
    puts JSON.generate(record)
    record
  end
  if ENV["RELATION"]
    require_relative "yield_signature"
    proofs = File.readlines(log).uniq.map { JSON.parse(_1) }
    original = File.read(File.join(dir, "sig/sigfactory/session_probe.rbs"))
    replacements = YieldSignature.derive(original, proofs, arms.first[:boot], program)
    raise "relations" unless replacements.size == 3
    variant = original.lines.map { |line| replacements.fetch(line.chomp, line.chomp) }.join("\n") + "\n"
    RBS::Parser.parse_signature(variant)
    combined = signatures.fetch(1).lines.map { |line| replacements.fetch(line.chomp, line.chomp) }.join("\n") + "\n"
    raise "missing" unless replacements.values.all? { combined.include?(_1) }
    [original, variant, combined].each do |rbs|
      Probe.project(program, rbs:, facts:Shop.facts, app:Shop.app_signatures) do |project|
        bodies = project.results.select { _1.owner == "::SessionProbe" }.to_h { [_1.name,_1.body] }
        puts "relation " + JSON.generate(rbs:rbs.lines.grep(/def |@saved|@key/),bodies:,diagnostics:project.diagnostics.map { |d,_| [d.line,d.message] })
      end
    end
  end
  raise unless arms.first == arms.last && arms.map { _1[:boot] }.uniq.one?
  raise diagnostics.inspect if diagnostics.uniq.size > 1
  if ENV["ABSENT_EDGE"]
    errors = File.readlines(log + ".exceptions").uniq.map { JSON.parse(_1) }
    raise "missing block" unless errors.one? && errors.first.fetch("name") == "empty"
    scope = Module.new
    scope.module_eval(program)
    probe = scope::SessionProbe.new
    raise "break" unless probe.other.equal?(false)
    begin
      probe.empty { 1 }
      raise "unexpected forwarding"
    rescue LocalJumpError => error
      raise unless "::#{error.class}" == errors.first.fetch("exception")
    end
    puts "exception " + JSON.generate(errors.first)
  end
  puts File.readlines(log).uniq if File.exist?(log)
end
