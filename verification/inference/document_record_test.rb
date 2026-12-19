require_relative "document_record"
src = <<~'SOURCE'
  def normalize(x)
    return unless x.is_a?(Hash)
    items = Array(x["items"] || x["item"]).map { |i| i.to_s.strip.downcase }
    items = items.select { |s| s.match?(FORMAT) }
    root = canonical(x["root"])
    if items.empty? || root.nil?
      return
    end
    tags = x["tags"]
    { title: x["title"].to_s.presence || items.first, items: items, root: root, tags: tags.nil? ? nil : Array(tags).map(&:to_s) }
  end
SOURCE
def infer(src)
  tree = Prism.parse(src)
  raise unless tree.success?
  DocumentRecord.infer(tree.value.statements.body.first)
end
raise unless infer(src)==["canonical",{"title"=>"::String","items"=>"::Array[::String]","root"=>"::String","tags"=>"::Array[::String]?"}]
raise if infer(src.sub("items.empty? ||","items.empty? &&"))
raise if infer(src.sub("items.first","items[1]"))
raise if infer(src.sub("map(&:to_s)","map(&:to_i)"))
raise if infer(src.sub("root.nil?", "tags.nil?"))
