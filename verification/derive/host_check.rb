# frozen_string_literal: true
require "json"
dir = ARGV.fetch(0)
changes = %w[scarp steep].map do |mode|
  prior,final = JSON.parse(File.read("#{dir}/#{mode}-modules.json"))
  raise unless prior["calls"].size == 314 && final["lost"].empty? && final["new_notes"].empty?
  removed = prior["entries"] - final["entries"]
  raise unless removed.size == 3 && removed.all? { _1.include?("services/overrides/") }
  raise unless final["added"].map(&:last).sort == %w[full_messages join join new]
  raise unless final["calls"].any? { |(path,_,_,name),kind,decls|
    path.end_with?("/typed_id.rb") && name == "inspect" && kind == "typed" && decls == ["::Kernel#inspect"] }
  puts [mode,final["calls"].map { _1[1] }.tally,final["entries"].size].inspect
  [removed.tally,final["added"].tally]
end
raise unless changes.first == changes.last
