# frozen_string_literal: true
require "test_helper"
require_relative "shadow_independence"
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root,"lib"))
  File.write(File.join(root,"probe.gemspec"),"Gem::Specification.new { |s| s.name = 'probe' }")
  file = File.join(root,"lib/probe.rb")
  File.write(file,<<~'SRC')
    module Chainable
      def tune
        to_s
        self
      end
      def unsafe(flag)
        return 1 if flag
        self
      end
    end
    class Parent
      include Chainable
    end
    class Child < Parent
      def score = 1
      def via_parent = tune.score
    end
    class Consumer
      def build = Child.new.tune
      def value = Child.new.tune.tune.score
    end
  SRC
  records = ShadowIndependence.scan(file)
  raise unless records.find { _1[:name] == :tune }.dig(:proof,:types) == ["self"]
  raise unless records.find { _1[:name] == :unsafe }.dig(:proof,:types) == ["::Integer","self"]
  status,_,err = Shop.sigfactory(root,"init")
  raise err unless status.zero?
  File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n")
  status,_,err = Shop.sigfactory(root,"rbs")
  raise err unless status.zero?
  sig = Dir[root+"/sig/**/*.rbs"].find { File.read(_1).include?("def tune:") } or raise
  text = File.read(sig)
  raise text unless text.include?("def tune: () ?{ (?) -> untyped } -> untyped")
  %w[untyped self].each do |type|
    File.write(sig,text.sub("def tune: () ?{ (?) -> untyped } -> untyped","def tune: () ?{ (?) -> untyped } -> #{type}"))
    project = Sigfactory::Project.open(root)
    rows = project.results.map { |r| [r.name,r.body] }
    diagnostics = project.diagnostics.map { |d,_| [d.line,d.message] }
    expected = type == "self" ? %w[::Integer ::Child ::Integer] : ["untyped"]*3
    raise unless rows.to_h.values_at("via_parent","build","value") == expected && diagnostics.empty? && project.failed.empty?
    p [type,rows,diagnostics,project.failed.keys]
  end
end
