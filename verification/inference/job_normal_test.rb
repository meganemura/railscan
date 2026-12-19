# frozen_string_literal: true
require "json"
audit = JSON.parse(File.read(ARGV.first))
raise unless audit["results"].size == 2
audit["results"].each do |r|
  raise unless r.values_at("lost","added","removed","invalidated").all?(&:empty?)
end
gains = audit["shared"].to_h
raise unless gains.size == 7 && gains.keys.all? { _1[1] == "return" }
raise unless gains[["::ShippingJob","return","perform"]] == "::String"
raise unless gains[["::ArchiveJob","return","perform"]] == "(::Coupon | nil)"
raise unless gains[["::DispatchJob","return","summary"]] == "(::String | nil)"
