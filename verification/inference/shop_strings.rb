# frozen_string_literal: true

# Compare two snapshots in a private copy of the shop. No real target
# can be selected. Never feed these observations back as signatures.
require "json"
require "tmpdir"
require "fileutils"
require_relative "string_certificates"
require_relative "../targets/own_results"

module Inference
  module ShopStrings
    SHOP = File.expand_path("../../test/fixture/shop", __dir__)
    module_function

    def requests(rows)
      methods = OwnResults.skeleton(SHOP).first
      rows.filter_map do |row|
        gem, path, target = row.fetch(:key).split(" ", 3)
        id = "::" + target.sub(/@\d+\z/, "").sub("::<<self#", ".")
        line = methods[id]
        next unless line && !line.overloaded && line.text.end_with?(" -> untyped\n")
        { gem:, path:, keys: [target], id:, digest: row.fetch(:digest) }
      end.group_by { _1[:id] }.values.select(&:one?).map(&:first)
    end

    def compare(cache, path, evidence: false)
      rows = JSON.parse(File.read(path), symbolize_names: true).fetch(:candidates).select { _1.fetch(:proof) }
      StringCertificates.verify(rows, File.read(File.join(SHOP, "Gemfile.lock")), cache)
      observe(requests(rows), evidence:)
    end

    def observe(asked, evidence:)
      Dir.mktmpdir do |dir|
        copy = File.join(dir, "shop")
        FileUtils.cp_r(SHOP, copy)
        File.write(File.join(dir, "asked.json"), JSON.generate(asked))
        script = <<~RUBY
          require "json"
          require #{File.expand_path("live_strings", __dir__).inspect}
          require_relative "config/environment"
          asked = JSON.parse(File.read("../asked.json"))
          before = Inference::LiveStrings.snapshot(asked, Dir.pwd, evidence: #{evidence.inspect})
          Rails.application.eager_load!
          after = Inference::LiveStrings.snapshot(asked, Dir.pwd, evidence: #{evidence.inspect})
          result = { before: before, after: after }
          result[:reread] = Inference::LiveStrings.snapshot(asked, Dir.pwd, evidence: true) if #{evidence.inspect}
          File.write("../observed.json", JSON.generate(result))
        RUBY
        File.write(File.join(copy, "observe.rb"), script)
        Bundler.with_unbundled_env do
          env = { "RAILS_ENV" => "test", "DATABASE_URL" => "sqlite3::memory:" }
          system(env, "bundle", "exec", "ruby", "observe.rb", chdir: copy, exception: true)
        end
        JSON.parse(File.read(File.join(dir, "observed.json")))
      end
    end
  end
end

puts JSON.pretty_generate(Inference::ShopStrings.compare(*ARGV)) if $PROGRAM_NAME == __FILE__
