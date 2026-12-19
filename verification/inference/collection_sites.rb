# frozen_string_literal: true
require "digest"

module CollectionSites
  module_function

  def extract(result,source,path,nodes)
    return [] unless result[:boot] && result[:closed] && result[:unnamed] == 0
    digest = Digest::SHA256.hexdigest(source)
    defs = nodes.group_by(&:name)
    result[:proof].flat_map do |(host,name),proof|
      next [] unless defs[name]&.one?
      fn = defs[name].first
      next [] unless proof[:digest] == digest && proof[:offset] == fn.location.start_offset
      next [] unless Digest::SHA256.hexdigest(source.byteslice(fn.location.start_offset...fn.location.end_offset)) == proof[:source]
      proof[:edges].grep(Hash).flat_map do |edge|
        next [] unless edge[:element]
        positions = [[:argument,edge[:argument],edge[:element]]]
        [:predicate,:projection].each do |role|
          hit = edge[role]
          positions << [role,hit[:range],hit[:contract][:type]] if hit
        end
        positions.map do |role,(a,b),type|
          {path:,digest:,host:,name:,role:,range:[a,b],expression:source.byteslice(a...b),type:,
            boot:result[:boot],edge:,verified:false}
        end
      end
    end
  end
end
