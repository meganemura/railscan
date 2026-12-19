# frozen_string_literal: true

# A shared Ruby definition can call two distinct methods on self. Check
# the real implementations in a disposable shop using an empty database.
require "bundler"
require "tmpdir"
require "fileutils"

if $PROGRAM_NAME == __FILE__
  Dir.mktmpdir do |dir|
    copy = File.join(dir, "shop")
    FileUtils.cp_r(File.expand_path("../../test/fixture/shop", __dir__), copy)
    script = <<~'RUBY'
      require_relative "config/environment"
      abort "expected in-memory shop" unless ActiveRecord::Base.connection_db_config.database == ":memory:"
      ActiveRecord::Schema.verbose = false
      load "db/schema.rb"
      order = Order.new(coupon_id: 7)
      rows = [:coupon, :line_items].map do |name|
        association = order.association(name)
        [association.method(:loaded!).owner, association.method(:stale_state).owner, association.loaded!]
      end
      abort rows.inspect unless rows.map(&:first).uniq.one? && rows.map { _1[1] }.uniq.size == 2 &&
                                rows.map(&:last) == [7, nil]
      puts rows.map(&:inspect)
    RUBY
    File.write(File.join(copy, "counterexample.rb"), script)
    Bundler.with_unbundled_env do
      env = { "RAILS_ENV" => "test", "DATABASE_URL" => "sqlite3::memory:" }
      system(env, "bundle", "exec", "ruby", "counterexample.rb", chdir: copy, exception: true)
    end
  end
end
