# frozen_string_literal: true
require "json"
%w[scarp steep].each do |checker|
  before,bound,top = %w[before bound top].map { JSON.parse(File.read("#{ARGV.first}/#{checker}-#{_1}.json")) }
  [bound,top].each do |run|
    raise unless before["paths"] == run["paths"] && before["calls"].map(&:first).tally == run["calls"].map(&:first).tally
    typed = [before,run].map { |r| r["calls"].select { _1[1] == "typed" && _1.last != "untyped" } }
    picks = run["calls"].select { _1.first.last == "pick" }.map(&:last)
    p [checker,typed.map(&:size),picks,run["notes"]-before["notes"]]
    raise unless (typed.first-typed.last).empty?
    if run.equal?(top)
      raise unless run["notes"] == before["notes"] && picks[2] == "(::String | ::Integer)"
    end
  end
end
