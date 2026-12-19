# frozen_string_literal: true
ENV["SIGFACTORY_CHECKER"] = ARGV.fetch(0)
require "test_helper"
require_relative "yield_fixture"
program = YieldFixture.program
lines = File.readlines(ENV.fetch("INPUT"))
error = JSON.parse(lines.grep(/^exception /).fetch(0).delete_prefix("exception "))
raise "source" unless error.fetch("source") == Digest::SHA256.hexdigest(program)
raise "boot" unless lines.grep(/^\{"boot"/).all? { JSON.parse(_1).fetch("boot") == error.fetch("boot") }
raise "scope" unless error.dig("outer","host") == "::SessionProbe"
raise "domain" unless error.fetch("name") == "empty" && error.dig("outer","selector") == "visit"
raise "arity" unless program.include?("def visit\n    yield self\n  end")
before = JSON.parse(lines.grep(/^relation /).fetch(2).delete_prefix("relation ")).fetch("rbs")
owner = error.fetch("outer").fetch("host")
name = error.fetch("name")
selector = error.fetch("outer").fetch("selector")
raise unless error.fetch("normal") == false && error.fetch("exception") == "::LocalJumpError"
base = "class #{owner}\n" + before.join + "end\n"
bottom = base.sub(/(def #{Regexp.escape(name)}: .* -> )untyped$/) { "#{$1}bot" }
overload = bottom.sub(/(def #{Regexp.escape(selector)}: .* )\?\{ \(self\) -> Result \} -> Result$/) do
  "#{$1}{ (self) -> Result } -> Result\n      | () -> bot"
end
raise unless [base, bottom, overload].uniq.size == 3
[base, bottom, overload].each_with_index do |rbs,i|
  RBS::Parser.parse_signature(rbs)
  Probe.project(program, rbs:, facts:Shop.facts, app:Shop.app_signatures) do |project|
    bodies = project.results.select { _1.owner == owner }.to_h { [_1.name,_1.body] }
    report = {body:bodies.fetch(name),producer:bodies.fetch(selector),
      diagnostics:project.diagnostics.map { |d,_| [d.line,d.message] }}
    puts JSON.generate(report)
    raise report.inspect unless report[:diagnostics].empty? && report[:body] == (i == 2 ? "bot" : "untyped")
    puts "candidate " + JSON.generate(boot:error.fetch("boot"),source:error.fetch("source"),rbs:) if i == 2
  end
end
