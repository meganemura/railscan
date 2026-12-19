# frozen_string_literal: true
# Probe argument independence only on normal completion, including
# cases that must stay pending when a boundary is incomplete.
require "test_helper"
require_relative "exit_gateway"
Sigfactory::Project.prepend(ExitGateway)
ENV["SIGFACTORY_LAST_STATEMENT"] = "1"
Dir.mktmpdir do |dir|
  Shop.copy(dir)
  path = "app/models/sample.rb"
  methods = {
    normal: 'bag.add(:key, Integer("1", exception: x))',
    earlier: 'n = Integer("1", exception: x); bag.add(:key, n)',
    guarded: 'return false if x; n = Integer("1", exception: x); bag.add(:key, n)',
    typed: 'n = Integer("1", exception: x); bag.typed(n)',
    mixed: 'n = Integer("1", exception: x); bag.mixed(n)',
    local: 'n = Integer("1", exception: x); n',
    block: 'n = Integer("1", exception: x); bag.add(n) { break }'
  }
  File.write(File.join(dir,path),"class Sample\n"+methods.map { |k,v| "def #{k}(x); #{v}; end" }.join("\n")+"\nend\n")
  File.write(File.join(dir,"sig/sample.rbs"), <<~RBS)
    class Sample
      def bag: () -> Bag
      #{methods.keys.map { "def #{_1}: (untyped x) -> untyped" }.join("\n")}
    end
    class Bag
      def add: (untyped, ?untyped, **untyped) -> String
      def typed: (Integer?) -> String
      def mixed: (untyped) -> String
               | (untyped) -> Integer
    end
  RBS
  checks = []
  arms = [nil,{bag:"::Sample"},{bag:"::Other"},nil].map do |owners|
    Thread.current[:gateways] = []
    Thread.current[:gateway_owners] = owners
    project = Sigfactory::Project.new(dir)
    project.reading(Shop.facts.libraries&.loaded || [])
    rows = project.results([path])
    returns = rows.to_h { [_1.name,_1.returns] }
    results = rows.to_h { [_1.name,_1.body] }
    decisions = rows.to_h do |row|
      method = Sigfactory::Results::Method.new(owner:"::Sample",name:row.name,singleton:false,overloaded:false,declared:false,family:[],library:nil)
      [row.name,Sigfactory::Results.verdict(method,[row],[]).first]
    end
    diagnostics = project.diagnostics([path]).map { |diag,_| diag.to_s }.sort
    checks << [returns,diagnostics]
    puts JSON.generate(owners: owners, decisions: decisions, diagnostic_count: diagnostics.size, returns: returns, results: results, evidence:Thread.current[:gateways])
    results
  end
  raise unless checks.uniq.one? && checks.first.first.fetch("guarded") == ["bool"]
  raise unless arms.first.size == methods.size && arms.first == arms.last && arms[2] == arms.first
  delta = arms[1].reject { |k,v| arms.first[k] == v }
  raise delta.inspect unless delta == %w[normal earlier guarded].to_h { [_1,"::String"] }
end
