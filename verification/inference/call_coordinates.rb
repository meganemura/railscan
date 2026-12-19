# frozen_string_literal: true
require "sigfactory"
require "fileutils"
require "tmpdir"
require_relative "job_outcomes"
app = ARGV.fetch(0)
Dir.mktmpdir do |copy|
  FileUtils.cp_r("#{app}/sig",copy)
  Dir.mkdir("#{copy}/app")
  File.write("#{copy}/Steepfile","target :app do\n  signature 'sig'\n  check 'app'\nend\n")
  path = "app/check.rb"
  source = <<~SRC
    class ShippingJob
      def perform(item)
        a = [1]
        b = ["x"]
        x = "日本語の注文"; a.fetch(0); b.fetch(0)
        y = "注文😀"; "値".upcase
      end
    end
  SRC
  File.write("#{copy}/#{path}",source)
  project = Sigfactory::Project.open(copy)
  project.reading(Sigfactory::Facts.load("#{app}/.sigfactory/facts.json").libraries.loaded)
  positions = project.call_files(project.checked_files).flat_map do |f|
    raise unless f["status"] == "typed"
    f.fetch("calls").map { [[f["path"],*_1.values_at("start","end","method_name")],_1["kind"],_1["return_type"]] }
  end
  ast = Prism.parse(source.b).value
  nodes = [ast]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  calls = nodes.grep(Prism::CallNode).sort_by { _1.location.start_offset }
  before,after = calls.map(&:location)
  raise unless before.start_column == after.start_character_column && before.end_column == after.end_character_column
  outcome = JobOutcomes.new({path:},positions)
  results = calls.map { |node| [node.slice,outcome.visit(node).map(&:type)] }
  p results
  raise unless results.map(&:last) == [["::Integer"],["::String"],["::String"]]
end
