# frozen_string_literal: true
require "test_helper"
require_relative "fresh_names"
Sigfactory::PlainShadows.prepend(FreshNames) if ENV["FRESH"] == "1"
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root,"lib"))
  File.write(File.join(root,"probe.gemspec"),"Gem::Specification.new { |s| s.name = 'probe' }")
  File.write(File.join(root,"lib/probe.rb"),<<~'SRC')
    class ClockFace
      %w[hour minute].each { |name| define_method(name) { 1 } }
      def label = to_s
      def compare(x) = self == x
    end
    class Hit
      %w[to_s].each { |name| define_method(name) { 1 } }
      def label = to_s
    end
    class Mutation
      %w[hour].each { |name| name.replace("to_s"); define_method(name) { 1 } }
      def label = to_s
    end
    class Argument
      %w[hour].each { |name| define_method(name, (name.replace("to_s"); proc { 1 })) }
      def label = to_s
    end
  SRC
  status,_,err = Shop.sigfactory(root,"init")
  raise err unless status.zero?
  File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n")
  status,_,err = Shop.sigfactory(root,"rbs")
  raise err unless status.zero?
  rows = JSON.parse(File.read(File.join(root,".sigfactory/results.json"))).fetch("methods")
  p rows.map { _1.values_at("owner","name","type") }
  raise unless rows.size == 5 && rows.count { _1["type"] } == (ENV["FRESH"] == "1" ? 2 : 0)
  raise if rows.any? { |r| r["type"] && r["owner"] != "::ClockFace" }
end
