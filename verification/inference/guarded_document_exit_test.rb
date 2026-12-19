require_relative "guarded_document_exit"

def example(guard,exception="raise Invalid",decl="::Hash#[]")
  src = <<~SRC
    def build
      doc = decode(body)
      if #{guard}
        #{exception}
      else
        { label: doc["title"].presence, other: doc["value"] }
      end
    end
  SRC
  fn = Prism.parse(src).value.statements.body.first
  pairs = {}
  fn.breadth_first_search do |n|
    if Prism::CallNode === n && [:[],:presence].include?(n.name)
      key = [n.location.start_offset,n.location.end_offset,n.name.to_s]
      type = n.slice.include?("title") ? "(nil | ::String)" : "::document_value"
      pairs[key] = [{"kind"=>"typed","method_decls"=>[n.name==:presence ? "::Object#presence" : decl],"return_type"=>type}]*2
    end
    false
  end
  GuardedDocumentExit.result(fn,fn.body.body.first,pairs)
end
guard = '!doc["title"].nil? && !doc["title"].is_a?(String)'
raise unless example(guard).first.values.map { _1[:type] }==["::String?","::document_value"]
raise if example(guard.gsub("title","other"))
raise if example(guard,"nil")
raise if example(guard,"raise Invalid","::Other#[]")
