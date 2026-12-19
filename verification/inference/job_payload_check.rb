# frozen_string_literal: true
require_relative "job_payloads"

data = JSON.parse(File.read(ARGV.fetch(0)),symbolize_names:true)
raise unless data[:rows].size == 1
row = data[:rows].first
raise unless row[:result] == "::Array[::String]" && row[:map][:model] == "LineItem"
sources = row[:origins].map { _1.merge(fields:_1.fetch(:fields).transform_keys(&:to_s)) }
raise unless sources.size == 2
a,b = sources
raise unless Payloads.join(sources) == Payloads.join(sources.reverse)
raise unless Payloads.join(sources) == "{ cursor: top, customer: ::Customer }"
raise if Inventory.concrete?(row[:type])
raise if Payloads.join([a,nil]) || Payloads.join([a,b.merge(fields:b[:fields].except("customer"))])
uncertain = b.merge(fields:b[:fields].merge("customer"=>{type:nil}))
raise if Payloads.join([a,uncertain])
raise unless Payloads.join([b,uncertain]) == "{ cursor: ::String, customer: top }"
review = data.fetch(:reviews)[1]
positions = review[:positions].map do |(path,start,finish,name),*rest|
  [[path,start.transform_keys(&:to_s),finish.transform_keys(&:to_s),name],*rest]
end
source = File.join(ARGV.fetch(1),row[:path])
raise unless Digest::SHA256.file(source).hexdigest == row[:sha]
node = Prism.parse_file(source).value.breadth_first_search { Prism::DefNode === _1 }
raise unless Payloads.map_exit(node,row[:path],positions)
raise if Payloads.map_exit(node,row[:path],positions.reject { _1.first.last == "sku" })
altered = positions.map { |p| p.first.last == "map" ? p[0...-1]+[["::Custom#map"]] : p }
raise if Payloads.map_exit(node,row[:path],altered)
p [row[:type],row[:result]]
# The block's leaf must already be typed before the result is injected.
head = row[:map].fetch(:head).first
raise unless row[:map].fetch(:links).first[3] == "::String"
outputs = data.fetch(:reviews).last.fetch(:positions).select { _1.first == head }
raise unless outputs.one? && outputs.first[3] == row[:result]
