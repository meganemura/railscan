# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "fresh_append"

program = <<~'APP'
  class Bucket
    def numbers
      build(1)
    end
    def names
      build("hello")
    end
    def latest_number
      numbers.last
    end
    def latest_name
      names.last
    end
    def head
      names.first
    end
    def boundary(input)
      build(input)
    end
    private
    def build(value)
      insert(list: [nil], item: value)
    end
    def insert(list:, item:)
      list << item
    end
  end
APP
proofs = FreshAppend.solve(program,generic: !!ENV["GENERIC"])
effect = FreshAppend.effect(program,proofs) if ENV["EFFECT"]
puts JSON.generate(proofs.merge(effect:effect))
Dir.mktmpdir do |root|
  FileUtils.mkdir_p(File.join(root,"lib"))
  File.write(File.join(root,"sample.gemspec"),"Gem::Specification.new { |s| s.name = 'sample' }")
  File.write(File.join(root,"lib/sample.rb"),program)
  status,_,err = Shop.sigfactory(root,"init")
  raise err unless status.zero?
  File.write(File.join(root,"config/sigfactory.rb"),"Sigfactory.types_from_bodies = true\n")
  status,_,err = Shop.sigfactory(root,"rbs")
  raise err unless status.zero?
  base = File.read(File.join(root,"sig/sigfactory/bucket.rbs"))
  [false,true].each do |projected|
    rbs = base.gsub(/(def (\w+): .* -> )untyped$/) do |before|
      proof = proofs[$2.to_sym]
      projected && proof ? $1 + proof.fetch(:type) : before
    end
    if ENV["TUPLE"] && projected
      proofs.each do |name,p|
        next unless Array === p[:result]
        rbs = rbs.sub("def #{name}: () ?{ (?) -> untyped } -> #{p[:type]}", "def #{name}: () ?{ (?) -> untyped } -> [#{p[:result].join(", ")}]")
      end
    end
    if ENV["GENERIC"] && projected
      proofs.each do |name,p|
        next if p[:args].empty?
        raise unless p[:args].one? && Array === p[:result]
        var = p[:args].first
        rbs = rbs.sub(/def #{name}: \(untyped (\w+)\) (.*) -> .*$/) do
          "def #{name}: [#{var}] (#{var} #{$1}) #{$2} -> [#{p[:result].join(", ")}]"
        end
      end
    end
    if projected && effect
      rbs = rbs.sub(/def #{effect[:name]}: \(.*\) (\?\{ .* \}) -> untyped$/) do
        "def #{effect[:name]}: [#{effect[:element]}] (#{effect[:inputs]}) #{$1} -> [#{effect[:result].join(", ")}]"
      end
    end
    Probe.project(program,rbs:,facts:Shop.facts,app:Shop.app_signatures) do |project|
      puts JSON.generate(rbs:,bodies:project.results.to_h { [_1.name,_1.body] },
        diagnostics:project.diagnostics.map { |d,_| [d.line,d.message] })
    end
  end
end
