# frozen_string_literal: true
require_relative "mixed_column"
attr = {"name"=>"slug","reads"=>"::String","type"=>"ActiveModel::Type::String","null"=>false}
model = {"name"=>"Item","attributes"=>[attr]}
routes = [:reader,:distinct_pluck].map { |mode| {model:"Item",field:"slug",mode:} }
infer = ->(rows) { MixedColumn.column(rows,"slug",model)&.fetch(:type) }
raise unless infer.call(routes) == "(::String | nil | ::Array[::String])"
attr["null"] = true
raise unless infer.call(routes) == "(::String | nil | ::Array[::String?])"
raise if infer.call(routes.take(1))
raise if infer.call(routes+[routes.first.merge(field:"other")])
raise if infer.call(routes+[routes.first.merge(mode: :unknown)])
attr["type"] = "Money"
raise if infer.call(routes)
puts "mixed column OK"
