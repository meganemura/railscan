# Reuse 1523 site matching and SHA validation on an unedited shop Writer
# output. Keep the independent fixed input manifest outside the facts.
require "test_helper"
one = File.expand_path(ARGV.fetch(0))
require File.join(one, "permit_archive")
require File.join(one, "permit_paths")
require_relative "tail"
require_relative "router"

class FlowShop < Minitest::Test
  BASE = "app/controllers/permit_path_controller.rb"
  CHILD = "app/controllers/other_writer_controller.rb"
  FILES = {
    BASE => PermitPaths::SOURCE,
    Router::PATH => Router::SOURCE,
    "app/controllers/path_consumer_controller.rb" => <<~SRC,
      class PathConsumerController < PermitPathController
        def known_use = known_hash[:x]
      end
    SRC
    "app/controllers/other_reader_controller.rb" => <<~SRC,
      class OtherReaderController < PermitPathController
        def clean = :foreign
      end
    SRC
    CHILD => <<~SRC
      class OtherWriterController < PermitPathController
        def install(value) = @_params = self
        def permit(*) = :foreign
      end
    SRC
  }.freeze

  def test_paths
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      FILES.each { |path, text| File.write(File.join(dir, path), text) }
      %w[facts rbs].each do |command|
        status, out, err = Shop.sigfactory(dir, command)
        assert_equal 0, status, out + err
      end
      facts = JSON.parse(File.read(File.join(dir, Sigfactory::Workspace::FACTS)))
      steep = File.join(dir, "Steepfile")
      File.write(steep, Sigfactory::Steepfile.with_libraries(File.read(steep), facts.fetch("libraries").fetch("loaded"), {}))
      call_path = File.join(dir, "flow.json")
      out, status = Open3.capture2e(Shop::UNBUNDLED, "scarp", "check", "--format=json", "--calls",
                                    "--output=#{call_path}", chdir: dir, unsetenv_others: true)
      assert_includes [0, 1], status.exitstatus, out
      records = JSON.parse(File.read(call_path)).fetch("files")
      calls = records.find { _1["path"] == BASE }.fetch("calls")
      source = FILES.fetch(BASE)
      context = PermitFacts.compare(BASE, source, facts).fetch(0)
      assert_empty PermitArchive.site_gaps(context, calls)
      reader = PermitPlan.candidates(source).fetch(0)
      grouped = calls.group_by { ApiDemand.location(_1) }
      gaps = ApiDemand.input_gaps(BASE, reader, grouped, facts)
      refute_includes gaps, :input_sha
      changed = PermitPlan.candidates(source.sub(":x)", ":y)")).fetch(0)
      assert_includes ApiDemand.input_gaps(BASE, changed, grouped, facts), :input_sha
      assert_includes gaps, :ahead_needs_review
      all = facts.fetch("inputs").fetch("files").keys.grep(/\.rb\z/).to_h do |path|
        [path, File.binread(File.join(dir, path))]
      end
      fixed = FILES.select { |path, _| path.start_with?("app/controllers/") }
      required = fixed.values.map { "::#{Prism.parse(_1).value.statements.body.first.constant_path.name}" }.sort
      audit = SourceRoots.audit("PermitPathController", all, facts)
      assert_empty audit[:input_gaps]
      assert_equal required, audit[:required]
      before = context[:roots].map { _1[:root] }.sort
      assert_equal required, before
      reduced = facts.merge("controllers" => facts["controllers"].reject { _1["name"] == "::OtherWriterController" },
                            "namespaces" => facts["namespaces"].reject { _1["name"] == "OtherWriterController" })
      after = PermitFacts.compare(BASE, source, reduced).first[:roots].map { _1[:root] }.sort
      assert_equal ["::OtherWriterController"], required - after
      assert_equal required - after, SourceRoots.audit("PermitPathController", all, reduced)[:absent]
      # Producer and inventory could lose the same input file.
      smaller = all.reject { |path, _| path == CHILD }
      assert_includes SourceRoots.input_gaps(smaller, facts), [CHILD, :missing]
      pins = reduced.dig("inputs", "files").reject { |k, _| k == CHILD }
      tampered = reduced.merge("inputs" => {"files" => pins, "digest" => Sigfactory::Inputs.digest_of(pins)})
      lost = SourceRoots.audit("PermitPathController", smaller, tampered)
      assert_empty lost[:input_gaps]
      assert_empty lost[:absent]
      assert_equal ["::OtherWriterController"], required - lost[:required]
      route = Flow::Tail.new(all.fetch(Router::PATH), :known_hash).analyze
      assert_equal [1], route[:paths].filter_map { _1[:parameter] }.uniq
      assert_equal 4, route[:paths].count { _1[:send] }
      report = {required:, before:, after:, truncated: lost[:required], base_sha: context[:file_sha256],
        ranges: context.values_at(:write_range, :read_range), input_gaps: gaps, route:, certified: false}
      File.write(ENV.fetch("ROUTES"), JSON.pretty_generate(report)) if ENV["ROUTES"]
      puts report.except(:route).inspect
    end
  end
end
