# frozen_string_literal: true
require "json"
%w[scarp steep].each do |checker|
  base,plain,bound = %w[before after generic].map { JSON.parse(File.read("#{ARGV.first}/#{checker}-#{_1}.json")) }
  raise unless base["notes"] == bound["notes"] && base["paths"] == bound["paths"]
  raise unless base["calls"].map(&:first).tally == bound["calls"].map(&:first).tally
  raise unless (base["calls"]-bound["calls"]).none? { _1[1] == "typed" && _1.last != "untyped" }
  writes = [base,plain,bound].map { |report| report["calls"].select { _1.first.last == "body=" }.map(&:last) }
  raise unless writes.first == writes.last && writes.last.last(4) == %w[nil ::Symbol ::String ::Integer]
  external = File.read("#{ARGV.first}/probe.rb").include?("def external(")
  if external
    raise unless writes.last.size == 6 && writes.last[0] == "untyped"
    raise unless writes.last[1].delete("() ").split("|").sort == %w[::Integer ::String nil]
  end
  changes = bound.fetch("calls") - base.fetch("calls")
  raise unless changes.map { _1.first.last }.sort == %w[[]= rstrip to_s]
  raise unless changes.all? { _1[1] == "typed" && _1.last == "::String" }
  p [checker,writes,plain["notes"]-base["notes"]]
end
