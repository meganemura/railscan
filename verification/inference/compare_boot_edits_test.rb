# frozen_string_literal: true
require_relative "compare_boot_edits"

def data(type)
  {"boot"=>"a"*64,"rows"=>[{"key"=>%w[Model instance check],"before"=>"(untyped x) -> untyped","after"=>type}]}
end
def compare(a,b)
  CompareBootEdits.compare(data(a),data(b)).first[:state]
end
raise unless compare("(::String x) -> untyped","(untyped x) -> bool") == "review"
raise unless compare("(untyped x) -> bool?","(untyped x) -> bool") == "conflict"
poly = "[R] (untyped x) ?{ () -> R } -> R?"
raise unless compare(poly,poly) == "identical"
raise unless compare(poly,poly.sub("()","(String)")) == "conflict"
begin
  CompareBootEdits.compare(data(poly),data(poly).merge("boot"=>"b"*64))
  raise "boot mismatch accepted"
rescue RuntimeError => e
  raise unless e.message == "different boots"
end
puts "comparison OK"
