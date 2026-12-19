# Shop-only path observations. A trace can refute a proposed dispatch.
# It cannot certify a universal obligation, even if all snapshots agree.
require "tmpdir"
require "json"
require_relative "source_roots"
one = File.expand_path(ARGV.fetch(0))
require File.join(one, "permit_snapshot")
source = PermitPaths::SOURCE
sha = Digest::SHA256.hexdigest(source)
raise unless sha == "1a94f9c45b552967c6e725cfc65a5c41c7c453e6d8f966da15869bff7ac06560"

def observe(obj, entry, *args, &block)
  calls = []
  trace = TracePoint.new(:call) do |t|
    next unless [:install, :clean, :params, :permit, :permit_filters, :permit!, :known_hash].include?(t.callee_id)
    calls << [t.callee_id, t.method_id, t.defined_class.to_s.gsub(/0x[0-9a-f]+/, "ID"), t.self.equal?(obj)]
  end
  result = trace.enable { obj.public_send(entry, *args, &block) }
  outcome = result.instance_of?(ActionController::Parameters) ? :container : result
  {entry:, calls:, outcome:, certified: false}
end

Dir.mktmpdir do |root|
  path = "permit_path_controller.rb"
  files = {path => source,
           "path_consumer_controller.rb" => "class PathConsumerController < PermitPathController
  def known_use = known_hash[:x]
  def foreign_use(input) = external(input)[:x]
  def unknown_use(&block) = unknown_write(&block)[:x]
end
",
           "other_reader_controller.rb" => "class OtherReaderController < PermitPathController
  def clean = :foreign
end
",
           "other_writer_controller.rb" => "class OtherWriterController < PermitPathController
  def install(value) = @_params = self
  def permit(*) = :foreign
end
"}
  files.each do |name, code|
    file = File.join(root, name)
    File.write(file, code)
    load file
  end
  inventory = Sigfactory::Reflect::Namespaces.new(root, ["."]).read
  facts = JSON.parse(JSON.generate(namespaces: inventory, controllers: Sigfactory::Reflect.controllers(root),
    inputs: {files: files.keys.to_h { |name| [name, Digest::SHA256.file(File.join(root, name)).hexdigest] }}))
  row = PermitFacts.compare(path, source, facts).fetch(0)
  raise row.inspect unless row[:roots].size == 4 && row[:missing].empty?
  cut = facts.merge("controllers" => facts["controllers"].reject { _1["name"] == "::OtherWriterController" })
  missing = PermitFacts.compare(path, source, cut).first.fetch(:missing)
  raise unless missing == ["::OtherWriterController"]
  before = PermitSnapshot.capture(root)
  routes = row[:roots].map do |r|
    obj = Object.const_get(r[:root]).new
    observed = observe(obj, :known_hash)
    raise unless observed[:outcome] == (r[:issues].empty? ? :container : :foreign)
    r.merge(observed)
  end
  raise unless before == PermitSnapshot.capture(root)
  routes.each do |r|
    edges = r[:calls].map { |name, original, owner, _| [name, original, owner] }
    expected = [[:known_hash, :known_hash, "PermitPathController"]]
    expected << (r[:issues].include?(:app_writer) ? [:install, :install, "OtherWriterController"] :
      [:install, :params=, "ActionController::StrongParameters"])
    if r[:issues].include?(:reader_changed)
      expected << [:clean, :clean, "OtherReaderController"]
    else
      expected << [:clean, :clean, "PermitPathController"]
      expected << [:params, :params, "ActionController::StrongParameters"]
      if r[:issues].include?(:app_writer)
        expected << [:permit, :permit, "OtherWriterController"]
      else
        %i[permit permit_filters permit!].each { |id| expected << [id, id, "ActionController::Parameters"] }
      end
    end
    raise edges.inspect unless edges == expected
  end
  require "stringio"
  original = $stdout
  begin
    $stdout = StringIO.new
    require File.join(one, "permit_refinement")
  ensure
    $stdout = original
  end
  loaded = PermitSnapshot.capture(root)
  refined = observe(PermitRefinement::ScopedController.new, :known)
  raise unless refined[:outcome] == :foreign
  # String module_eval inherits its caller's lexical refinements.
  module LexicalHost
    using PermitRefinement::Alternate
    module Box; end
    def self.compile(text)
      Box.module_eval(text)
      Box.const_get(:PermitPathController, false)
    end
  end
  hidden = observe(LexicalHost.compile(source).new, :known_hash)
  raise hidden.inspect unless hidden[:outcome] == :foreign
  foreign = Object.new
  def foreign.permit(*) = :foreign
  external = observe(PermitPathController.new, :external, foreign)
  kept = observe(PermitPathController.new, :unknown_write) { |_| }
  replaced = observe(PermitPathController.new, :unknown_write) { |obj| obj.install(foreign) }
  victim = PermitPathController.new
  interference = TracePoint.new(:call) do |t|
    victim.instance_variable_set(:@_params, foreign) if t.self.equal?(victim) && t.method_id == :clean
  end
  late = interference.enable { observe(victim, :known_hash) }
  raise unless [external, kept, replaced, late].map { _1[:outcome] } == [:foreign, :container, :foreign, :foreign]
  after = PermitSnapshot.capture(root)
  raise unless loaded == after && before[:bodies] == after[:bodies]
  changes = before[:methods].zip(after[:methods]).filter_map { |a,b| b unless a == b }
  raise changes.inspect unless changes.map { _1[:name] } == ["permit"] && !changes.first[:ahead].empty?
  # Hold the loaded refinement fixed. Recompile the same class at the same path.
  ordinary = observe(PermitPathController.new, :known_hash)
  module LexicalHost
    using PermitRefinement::Alternate
    def self.reload(text, file)
      Object.module_eval(text, file, 1)
    end
  end
  LexicalHost.reload(source, File.join(root, path))
  rebound = observe(PermitPathController.new, :known_hash)
  raise unless ordinary[:outcome] == :container && rebound[:outcome] == :foreign
  last = PermitSnapshot.capture(root)
  raise last.keys.reject { |k| after[k] == last[k] }.inspect unless after == last
  [refined, hidden, rebound].each do |r|
    raise unless r[:calls].any? { |name, _, target, _| name == :permit && target.start_with?("#<refinement:") }
  end
  controls = {refined:, hidden:, external:, kept:, replaced:, late:, ordinary:, rebound:}
  # Fixture oracle from independent input files, never derived from emitted
  # rows or either boot inventory. This is a lower bound for this test only.
  roots = SourceRoots.inventory(files, "PermitPathController")
  raise unless roots.is_a?(Array) && roots.size == 4
  owner = "::PermitPathController"
  scoped = "::PermitRefinement::ScopedController"
  box = "::LexicalHost::Box::PermitPathController"
  scoped_sha = Digest::SHA256.hexdigest(PermitRefinement::SOURCE)
  required = roots.map { [sha, _1, "known_hash", "load"] } + [
    [scoped_sha, scoped, "known", "refined"], [sha, box, "known_hash", "hidden"],
    [sha, owner, "external", "external"], [sha, owner, "unknown_write", "kept"],
    [sha, owner, "unknown_write", "replaced"], [sha, owner, "known_hash", "late"],
    [sha, owner, "known_hash", "ordinary"], [sha, owner, "known_hash", "rebound"]
  ]
  errors = {refined: :refinement, hidden: :refinement, external: :external_value,
            kept: :unknown_callback, replaced: :unknown_callback, late: :interference,
            ordinary: :ahead, rebound: :refinement}
  controls.each do |branch, r|
    r[:root] = {refined: scoped, hidden: box}.fetch(branch, owner)
    r[:issues] = [errors.fetch(branch)]
    r[:branch] = branch
  end
  traces = {}
  rows = (routes + controls.values).map do |r|
    branch = r.fetch(:branch, :load)
    text = branch == :refined ? PermitRefinement::SOURCE : source
    key = [Digest::SHA256.hexdigest(text), r[:root], r[:entry].to_s, branch.to_s]
    args = Sigfactory::Bodies.of(text).select { _1.key.end_with?("#clean@0") }
    raise unless args.one?
    ast = Prism.parse(text).value.statements.body.first.body.body.grep(Prism::DefNode)
    application = PermitPlan.application(ast.find { _1.name == :clean })
    raise unless application.first == [[120]]
    traces[key.join("/")] = r[:calls]
    {source_sha256: key[0], root: key[1], entry: key[2], branch: key[3],
     arguments: ["symbol:x"], observed: r[:outcome], reasons: r[:issues],
     decision: r[:issues].empty? ? :pending : :reject, certified: false}
  end
  raise unless rows.count { _1[:decision] == :pending } == 2 && rows.none? { _1[:certified] }
  keys = rows.map { _1.values_at(:source_sha256, :root, :entry, :branch) }
  raise unless required.sort == keys.sort && keys.uniq == keys
  double_cut = cut.merge("namespaces" => facts["namespaces"].reject { _1["name"] == "OtherWriterController" })
  [facts, cut, double_cut].zip([[], missing, missing]).each do |input, expected|
    raise unless SourceRoots.compare(files, "PermitPathController", input["controllers"], input["namespaces"]) == expected
  end
  both = PermitFacts.compare(path, source, double_cut).first
  raise unless both[:missing].empty? && roots - both[:roots].map { _1[:root] } == missing
  report = {scope: "shop_controls", complete: false, required:, rows:,
            pending: (row[:requires] + row[:remaining].map(&:to_s)).uniq,
            missing:, double_cut_missing_in_facts: both[:missing]}
  File.write(ENV.fetch("TRACE_OUT"), JSON.pretty_generate(traces)) if ENV["TRACE_OUT"]
  puts JSON.generate(report)
end
