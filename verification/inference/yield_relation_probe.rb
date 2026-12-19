# frozen_string_literal: true
# Compare candidate relations, including calls without a block and
# nonlocal exits. A changed diagnostic is not a solved position.
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "yield_observe" if ENV["OBSERVE"] == "1"
program = <<~APP
  class SessionProbe
    def visit
      yield self
    end
    def name
      "example"
    end
    def title
      visit { |s| s.name }
    end
    def count
      visit { 1 }
    end
    def other
      visit { break false }
    end
    def empty
      visit
    end
  end
APP
%w[unknown optional required].each do |mode|
  signature = case mode
  when "unknown" then "() ?{ (?) -> untyped } -> untyped"
  when "optional" then "[Result] () ?{ (self) -> Result } -> Result"
  when "required" then "[Result] () { (self) -> Result } -> Result"
  end
  rbs = <<~RBS
    class SessionProbe
      def visit: #{signature}
      def name: () -> ::String
      def title: () -> untyped
      def count: () -> untyped
      def other: () -> untyped
      def empty: () -> untyped
    end
  RBS
  Probe.project(program,rbs:,facts:Shop.facts,app:Shop.app_signatures) do |project|
    rows = project.results.select { _1.owner == "::SessionProbe" }
    diagnostics = project.diagnostics.map { |d,_| [d.line,d.message] }
    puts JSON.generate(mode:,checker:project.class.name,results:rows.to_h { [_1.name,_1.body] },diagnostics:)
  end
end
