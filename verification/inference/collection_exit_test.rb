require_relative "collection_exit"
require "uri"

def shape(body)
  tree = Prism.parse("def convert(*args); #{body}; end")
  raise unless tree.success?
  CollectionExit.derive(tree.value.statements.body.first)
end
raise unless shape('args.map { |v| "item #{v}" }').first == "::Array[::String]"
raise if shape('args.map { |v| "#{return nil if v}" }')
raise if shape('args.map { |v| next if v; "a" }')
raise if shape('args.map { |v| break 42 }')
raise if shape('args.map { |v| v }')
raise unless URI.join("https://a.example/", "/item").origin == "https://a.example"
raise if URI.parse("custom:x").respond_to?(:origin)
puts "collection exits OK"
