# frozen_string_literal: true

require_relative "derive"
require "tmpdir"
Dir.mktmpdir do |dir|
  Dir.mkdir("#{dir}/app")
  Dir.mkdir("#{dir}/db")
  File.write("#{dir}/db/schema.rb","")
  source = <<~APP
    module Batch
      def run(xs)
        items = [*xs]
        width(values: items)
      end
      private
      def width(values:)
        values.count
      end
    end
  APP
  check = lambda do |s,disabled = []|
    File.write("#{dir}/app/batch.rb",s)
    job = RailsFacts::Derive.new(dir,{},[],disabled)
    job.run
    job.rows.fetch(0)[:type]
  end
  raise unless check.call(source) == "::Integer"
  raise if check.call(source,["private_array_keyword"])
  raise if check.call(source.sub("private","public"))
  raise if check.call(source.sub("width(values: items)", "width(values: xs); width(values: items)"))
  raise if check.call(source.sub("values.count","values = other; values.count"))
  raise if check.call(source.sub("[*xs]","[*xs]; items = other"))
end
