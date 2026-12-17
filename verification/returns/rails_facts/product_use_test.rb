# frozen_string_literal: true

require_relative "derive"
require "tmpdir"
Dir.mktmpdir do |root|
  Dir.mkdir("#{root}/app")
  Dir.mkdir("#{root}/db")
  File.write("#{root}/db/schema.rb","")
  source = <<~APP
    class Batch < ApplicationRecord
      Row = Data.define(:entries) do
        def count = entries.size
      end
      def self.build(xs)
        xs.map { |x| Row.new([x]) }
      end
    end
    Batch.build(items).map { |r| r.count }
  APP
  check = lambda do |s,disabled = [],line = 5|
    File.write("#{root}/app/batch.rb",s)
    method = {"line"=>line,"sha"=>Digest::SHA256.hexdigest(s)}
    job = RailsFacts::Derive.new(root,{"Batch"=>{"methods"=>{"self.build"=>method}}},[],disabled)
    job.run
    job.rows.last[:type]
  end
  raise unless check.call(source) == "::Integer"
  raise if check.call(source,["Data.define"])
  raise if check.call(source,[],6)
  raise if check.call(source.sub("[x]","x"))
  raise if check.call(source.sub("r.count","r = other; r.count"))
end
