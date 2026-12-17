# frozen_string_literal: true

require_relative "derive"
require "tmpdir"
Dir.mktmpdir do |dir|
  Dir.mkdir("#{dir}/db")
  Dir.mkdir("#{dir}/app")
  File.write("#{dir}/db/schema.rb",'create_table("ships") { |t| t.integer "port" }')
  check = lambda do |mutation,disabled = []|
    File.write("#{dir}/app/ship.rb", <<~APP)
      class Ship < ActiveRecord::Base
        def total
          q = Ship.all
          #{mutation}
          q.dup.count
        end
      end
    APP
    job = RailsFacts::Derive.new(dir,{},[],disabled)
    job.run
    job.rows.last[:type]
  end
  raise unless check.call("q.where!(id: Ship.group(:port))") == "::Integer"
  raise unless check.call("q.merge!(Ship.where(port: 1)) if test") == "::Integer"
  raise if check.call("q.merge!(Ship.group(:port)) if test")
  raise if check.call("q.group!(:port)")
  raise if check.call("q = q.group(:port) if test")
  raise if check.call("other = q; other.group!(:port)")
  raise if check.call("q.where!(id: 1)",["outer_relation"])
end
