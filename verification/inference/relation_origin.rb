# frozen_string_literal: true

# Optional conjunction with ① relation_methods.json, never an additive
# second method declaration. A missing or revoked peer row blocks replay.
module RelationOrigin
  module_function
  def match(rows,source,proof)
    owner = proof[:owner].delete_prefix("::")
    method = "self.#{proof[:name]}"
    hits = rows.select { _1.values_at("owner","method") == [owner,method] }
    return unless hits.one?
    hit = hits.first
    return if hit["reason"] || hit["type"] != proof[:relation]
    site,runtime = hit.values_at("site","runtime")
    return unless site && runtime
    return unless site.values_at("path","line","sha") == [source[:path],source[:site].first,source[:sha]]
    return unless runtime.values_at("original","line","sha") == [proof[:name].to_s,source[:site].first,source[:sha]]
    return unless runtime["file"].to_s.end_with?("/#{source[:path]}")
    chain = proof[:proof].map { _1.fetch(:method).to_s }
    return unless hit["chain"] == chain && hit["keys"] == []
    deps = ["relation_methods","#{owner}.#{proof[:name]}",*chain.map { "query.#{_1}" }]
    hit if hit["deps"] == deps
  end
end
