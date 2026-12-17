# frozen_string_literal: true

require_relative "derive"
require "tmpdir"
Dir.mktmpdir do |root|
  Dir.mkdir("#{root}/db")
  Dir.mkdir("#{root}/app")
  File.write("#{root}/db/schema.rb","")
  File.write("#{root}/Gemfile.lock","    activemodel (8.1.4)\n    nokogiri (1.19.7-x86_64-linux-gnu)\n")
  File.write("#{root}/app/list.rb", <<~APP)
    def counts(obj,xs)
      obj.errors.full_messages
      obj.errors.count
      fragment = Nokogiri::HTML5.fragment("")
      fragment.children.count
      xs.group_by(&:first).transform_values { |a| a.map(&:last).uniq.count }
      xs.transform_values { |a| a.map(&:last).uniq.count }
    end
    def unknown(obj)
      obj.errors.count
      fragment = other
      fragment.children.count
    end
  APP
  job = RailsFacts::Derive.new(root)
  job.run
  raise unless job.rows.sort_by { _1[:site][:offset] }.map { _1[:type] } == ["::Integer"]*3 + [nil]*3
end
