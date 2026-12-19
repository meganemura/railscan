require "sigfactory"
require "fileutils"
require_relative "exits"
require_relative "cases"
class ActionExperiment < Sigfactory::CLI
  def project_exits(out)
    project = Sigfactory::Project.open(Dir.pwd)
    declared,facts = declared_facts(project)
    base = @workspace.decisions(@workspace.results_key(facts,project.checked_files)) or raise "stale"
    sources = outlines(project,facts)
    path = "app/controllers/action_exit_probe_controller.rb"
    text = File.binread(path)
    node = Prism.parse(text).value.statements.body.fetch(0)
    defs = node.body.body
    raise unless defs.size == CASES.size
    plans = []
    methods = base.methods.map do |m|
      next m unless m.owner == "::#{node.constant_path.slice}" && !m.singleton
      index = defs.index { _1.name.to_s == m.name }
      next m unless index
      definition = defs.fetch(index)
      plan = Exits.new.result(definition)
      raise m.name unless plan[:type] == CASES.values[index]
      plans << plan.merge(path:,sha:Digest::SHA256.hexdigest(text),byte:definition.name_loc.start_offset,
        name:m.name,previous:m.type,accepted:false)
      next m if m.type
      m.with(type:plan.fetch(:type),reason:nil,pure:false)
    end
    raise plans.size.inspect unless plans.size == CASES.size
    before,after = [base,base.with(methods:methods)].map do |decisions|
      Sigfactory::Signatures.of(facts,declared,sources,@workspace.contracts,decisions,
        written:written(project,facts),calls:@workspace.module_calls(project.checked_files))
    end
    Dir.mkdir(out)
    changed = after.keys.select { after[_1] != before[_1] }
    raise changed.inspect unless changed == ["action_exit_probe_controller.rbs"]
    path = changed.first
    raise unless File.read("sig/sigfactory/#{path}") == before[path]
    RBS::Parser.parse_signature(after[path])
    File.write("#{out}/#{path}",after[path])
    File.write("#{out}/plans.json",JSON.pretty_generate(plans))
    puts [plans.size,plans.count { _1[:previous] },plans.count { !_1[:previous] }].inspect
  end
end
Dir.chdir(ARGV.fetch(0))
ActionExperiment.new.project_exits(ARGV.fetch(1))
