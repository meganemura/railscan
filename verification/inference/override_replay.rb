# frozen_string_literal: true

require_relative "writer_replay"

module Inference
  module OverrideReplay
    module_function

    def compare(audit)
      writers = audit.fetch(:writers).select { |id, row| id.end_with?("#set_header") && row[:projection] }
      requests = ShopStrings.requests(writers.values).map do |request|
        request.merge(writers.fetch(request[:id]).slice(:projection, :line))
      end
      consumers = audit.fetch(:forwards).select { |_, r| r.dig(:forward, :name).to_s == "set_header" }
      raise "empty control" if requests.empty? || consumers.empty?
      events = observe(requests)
      first, modified, restored = events.map { |event| event.fetch("snapshot") }
      raise "unexpected wrapper return" unless events.map { _1.fetch("value") } == ["input", false, "input"]
      raise "wrapper changed" unless events.map { _1.fetch("wrapper") }.uniq.one?
      raise "missing restoration" unless first == restored
      raise "unexpected control" unless first.values.all? { _1.first == "observed" }
      raise "override missed" unless modified.fetch("::Rack::Response#set_header").first == "overridden"

      # These consumers depend on the whole finite cohort, without
      # granting that the cohort covers actual dispatch.
      graph = IncrementalGraph.new({})
      steps = events.map do |event|
        rows = SnapshotReplay.rows(event.fetch("snapshot"))
        consumers.each_key do |id|
          rows[[:cohort, id]] = Equation.new([], first.keys.map { [:request, _1] }, [])
        end
        touched = graph.reconcile(rows)
        raise "stale evidence" unless graph.snapshot == ResultGraph.new(rows).solve
        blocked = consumers.keys.reject { graph.fetch([:cohort, _1]).settled? }
        { value: event.fetch("value"), touched: touched.size, blocked: blocked.size }
      end
      raise "failed retraction" unless steps.map { _1[:blocked] } == [0, consumers.size, 0]
      steps
    end

    def observe(requests)
      Dir.mktmpdir do |dir|
        copy = File.join(dir, "shop")
        FileUtils.cp_r(ShopStrings::SHOP, copy)
        File.write(File.join(dir, "asked.json"), JSON.generate(requests))
        script = <<~RUBY
          require #{File.expand_path("live_strings", __dir__).inspect}
          require_relative "config/environment"
          Rails.application.eager_load!
          asked = JSON.parse(File.read("../asked.json"))
          klass = Class.new(Rack::Response)
          instance = klass.new
          read = lambda do
            { wrapper: instance.method(:location=).source_location,
              value: instance.public_send(:location=, "input"),
              snapshot: Inference::LiveStrings.snapshot(asked, Dir.pwd, evidence: true) }
          end
          events = [read.call]
          klass.define_method(:set_header) { |_key, _value| false }
          events << read.call
          klass.remove_method(:set_header)
          events << read.call
          File.write("../events.json", JSON.generate(events))
        RUBY
        File.write(File.join(copy, "override.rb"), script)
        Bundler.with_unbundled_env do
          env = { "RAILS_ENV" => "test", "DATABASE_URL" => "sqlite3::memory:" }
          system(env, "bundle", "exec", "ruby", "override.rb", chdir: copy, exception: true)
        end
        JSON.parse(File.read(File.join(dir, "events.json")))
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(Inference::OverrideReplay.compare(Inference::WriterAudit.scan(ARGV.fetch(0))))
end
