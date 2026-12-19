# frozen_string_literal: true

require "sigfactory"
require "sigfactory/cli"
require "scarp"
require "tmpdir"
require_relative "scope_context"

module Inference
  module ScopeReplay
    module_function

    def run(dir, active)
      Dir.mktmpdir do |temp|
        root = File.join(temp, "shop")
        FileUtils.cp_r(dir, root)
        project, facts, = Sigfactory::CLI.new(root: root, stdout: $stderr).send(:prepare, frozen: true)
        raise "missing shop facts" unless facts && facts.models.size == 8
        raw = JSON.parse(File.read(File.join(root, Sigfactory::Workspace::FACTS)))
        signatures = Dir.glob("#{root}/sig/**/*.rbs")
        raise "found app signatures" unless signatures.all? { _1.start_with?("#{root}/sig/sigfactory/") }
        plans = raw.fetch("models").flat_map do |model|
          next [] if model.fetch("scope_extensions").empty?
          path = File.join(root, model.fetch("path"))
          rbs = signatures.select { File.read(_1).include?("class ::#{model.fetch("name")} < ") }
          next [] unless rbs.one?
          ScopeContext.plans(File.read(path), model, File.read(rbs.first))
        end
        raise "expected one scope" unless plans.one?
        plan = plans.first
        if active
          path = File.join(root, plan.path)
          File.write(path, plan.annotate(File.read(path)))
          File.write(File.join(root, "sig/context.rbs"), plan.signature)
        end
        [project, Sigfactory::Project.new(root).read_as(project)].to_h do |checker|
          files = checker.call_files(checker.checked_files)
          raise "incomplete" unless files.all? { _1["status"] == "typed" }
          results = checker.results([plan.path]).map { [_1.owner, _1.name, _1.body] }
          [checker.class.name, { files:, results: }]
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  dir = File.expand_path(ARGV.fetch(0))
  puts JSON.generate([false, true].map { Inference::ScopeReplay.run(dir, _1) })
end
