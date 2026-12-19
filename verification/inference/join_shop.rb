# frozen_string_literal: true

# Run with the 1523/5a0c319a evidence producers in the implementation tree.
require "tmpdir"
require "fileutils"
require "stringio"
require "sigfactory/cli"
require_relative "rails_flow"
require_relative "flow_overlay"
require_relative "flow_paths"
require_relative "write_domains"
require File.expand_path("verification/returns/derived_rbs")

module EntryConstraints
  def parameter_types(owner, method)
    return super if method.singleton
    ENTRIES.fetch([owner,method.name], {}).merge(super)
  end
end

def copy(root)
  source = File.expand_path("test/fixture/shop")
  Dir.mkdir(root)
  %w[app test config bin vendor Gemfile Gemfile.lock Rakefile Steepfile].each do |name|
    FileUtils.cp_r(File.join(source,name),root)
  end
  FileUtils.mkdir_p(["#{root}/db","#{root}/sig"])
  FileUtils.cp("#{source}/db/schema.rb","#{root}/db/")
  File.open("#{root}/config/sigfactory.rb","a") { _1.puts "\nSigfactory.types_from_bodies = true" }
  Bundler.with_unbundled_env do
    env = { "RAILS_ENV" => "development", "DATABASE_URL" => nil, "BUNDLE_GEMFILE" => "#{root}/Gemfile" }
    script = 'abort unless ActiveRecord::Base.connection_db_config.database == "db/development.sqlite3"; ActiveRecord::Schema.verbose = false; load "db/schema.rb"'
    system(env,"bundle","exec","ruby","-r./config/environment","-e",script,chdir: root,exception: true)
  end
end

def measure(root, exports, dsl)
  copy(root)
  OVERLAY.each { |r| raise unless Digest::SHA256.file(File.join(root,r.fetch("file"))).hexdigest == r.fetch("sha") }
  extra = (exports - OVERLAY).group_by { _1.values_at("kind","target") }.map do |(kind,target),rows|
    methods = rows.map do |row|
      raise unless Digest::SHA256.file(File.join(root,row.fetch("file"))).hexdigest == row.fetch("sha")
      "  def #{row['singleton'] ? 'self.' : ''}#{row.fetch('selector')}: (#{row.fetch('args').join(', ')}) ?{ (untyped) -> untyped } -> #{row.fetch('type')}"
    end
    "#{kind} ::#{target}\n#{methods.join("\n")}\nend\n"
  end.join
  File.write("#{root}/sig/derived.rbs",extra) unless extra.empty?
  raise unless Sigfactory::CLI.new(root:,stdout: StringIO.new).run(["rbs"]).zero?
  reader, facts = Sigfactory::CLI.new(root:).send(:prepare, frozen: true)
  raise unless reader && facts.types_from_bodies
  files = reader.call_files(reader.checked_files)
  raise unless files.all? { _1["status"] == "typed" }
  calls = files.flat_map do |file|
    file.fetch("calls").map do |call|
      [[file.fetch("path"), *call.values_at("start","end","method_name")],call["kind"],call["method_decls"]]
    end
  end
  notes = files.flat_map { |file| file.fetch("diagnostics").map { [file["path"],_1] } }.tally.to_a
  writer = AppSlots.score(root)
  used = DerivedRbs.render(root,dsl)
  first = AppSlots.score(root)
  paths = ENV["PATHS"] ? FlowPaths.run(root) : []
  path_used = DerivedRbs.render(root,paths) unless paths.empty?
  rows = AppSlots.score(root)
  [writer,rows].each { |r| p [r.group_by { _1[:state] }.transform_values(&:size), r.flat_map { _1[:slots] }.compact.size] }
  p [calls.map { _1[1] }.tally,notes.sum(&:last)]
  {writer:,first:,paths:,path_used:,rows:,calls:,notes:,used:,extra:,results: JSON.parse(File.read("#{root}/.sigfactory/results.json"))}
end

raise unless ENV["RAILS_ENV"] == "development" && !ENV["DATABASE_URL"]
out, evidence = ARGV
exports, dsl = %w[exports dsl].map { evidence ? JSON.parse(File.read("#{evidence}/#{_1}.json")) : [] }
OVERLAY = ENV["OVERLAY"] ? exports.select { _1["target"] == _1["owner"] } : []
Sigfactory::Signatures.singleton_class.prepend(FlowOverlay) unless OVERLAY.empty?
Dir.mktmpdir do |dir|
  before = measure("#{dir}/a",exports,dsl)
  flow = RailsFlow.new("#{dir}/a")
  writes = WriteDomains.new("#{dir}/a",flow) if ENV["WRITES"]
  ENTRIES = writes ? writes.hypotheses : flow.hypotheses
  Sigfactory::Signatures::Writer.prepend(EntryConstraints)
  after = measure("#{dir}/b",exports,dsl)
  other = RailsFlow.new("#{dir}/b")
  raise unless [flow.sources,flow.models,flow.edges] == [other.sources,other.models,other.edges]
  before[:rows].zip(after[:rows]).each do |a,b|
    raise unless a.values_at(:file,:line,:key,:sha) == b.values_at(:file,:line,:key,:sha) && a[:slots].size == b[:slots].size
  end
  File.write(out,JSON.pretty_generate({
    grade: "conditional research only, never use for rename", overlay: OVERLAY, entries: ENTRIES.to_a,
    axioms: ["Rails generated column and association readers", "where belongs_to record overload", "normal return types in generated RBS"],
    requires: ["all external and internal entries match the non-nil model and selector constraints",
               "assignment dominates reads without rebinding", "single-record writes obey the generated non-null attribute write contracts, no implicit coercion beyond declared inputs", "stable dispatch, constants, model set and boot across environments"],
    revoke: "discard whole graph on any change to app, boot, schema, dependencies, inputs or assumptions",
    write_edges: writes&.edges, sources: flow.sources, schema: Digest::SHA256.file("#{dir}/a/db/schema.rb").hexdigest,
    models: flow.models, edges: flow.edges, exports:, dsl:, before:, after:
  }))
end
