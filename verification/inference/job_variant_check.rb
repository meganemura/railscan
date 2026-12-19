# frozen_string_literal: true
require_relative "job_payloads"
r = JSON.parse(File.read(ARGV.first),symbolize_names:true)
raise unless r[:rows].one?
job = r[:rows].first
inputs = job[:origins].map { _1.merge(fields:_1.fetch(:fields).transform_keys(&:to_s)) }
a,b = inputs
raise if Payloads.join(inputs)
raise unless Payloads.variants(inputs.reverse) == job[:type]
raise unless Payloads.variants(inputs+[a]) == job[:type]
raise if Payloads.variants(inputs+[nil])
common = ENV["NESTED"] == "1" ? "account" : "customer"
if common == "account"
  raise unless inputs.all? { _1.dig(:fields,"account",:children,:customer,:type) == "::Customer" }
end
raise if Payloads.variants([a,b.merge(fields:b[:fields].except(common))])
raise if Payloads.variants([a,b.merge(fields:b[:fields].merge(common=>{type:nil}))])
raise unless job[:type].include?("cursor: top") && job[:type].include?("trace: ::String")
raise if Inventory.concrete?(job[:type])
raise unless job[:result] == "::Array[::String]"
head = job.fetch(:map).fetch(:head).first
result = r[:reviews].last.fetch(:positions).select { _1.first == head }
raise unless result.one? && result.first[3] == job[:result]
p [job[:type],job[:result]]
