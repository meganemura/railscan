# frozen_string_literal: true
require_relative "concern_links"

module ConcernDispatch
  module_function

  # A single source site may require several generated readers, one per host.
  # Never intersect the ledger with the observed hosts to discard alternatives.
  def reconcile(claim,fn,source,path,ledger)
    return unless claim[:rbs] && claim[:boot] == ledger["boot"]
    parents = claim.fetch(:parents,{}).transform_values do |parent|
      nodes = []
      Prism.parse(source).value.breadth_first_search do |node|
        nodes << node if Prism::DefNode === node && Digest::SHA256.hexdigest(node.slice) == parent[:source]
        false
      end
      return unless nodes.one?
      reconcile(parent,nodes.first,source,path,ledger) or return
    end
    return unless claim[:source] == Digest::SHA256.hexdigest(fn.slice)
    return unless source.byteslice(fn.location.start_offset...fn.location.end_offset) == fn.slice
    parsed = Prism.parse(source)
    return unless parsed.success?
    fn = parsed.value.breadth_first_search { |n| Prism::DefNode === n && n.location.start_offset == fn.location.start_offset && n.slice == fn.slice }
    return unless fn
    sha = Digest::SHA256.hexdigest(source)
    wanted = Hash.new { |h,k| h[k] = [] }
    claim[:contexts].each_value do |context|
      context[:edges].each do |owner,name,_,_,start,_,finish,declaring|
        call = fn.breadth_first_search do |n|
          Prism::CallNode === n && n.name == name && n.location.start_offset == start && n.location.end_offset == finish
        end
        return unless call
        loc = call.location
        a = {"line"=>loc.start_line,"column"=>loc.start_column}
        b = {"line"=>loc.end_line,"column"=>loc.end_column}
        wanted[[path,sha,a,b,name.to_s]] << "::#{declaring || owner}##{name}"
      end
    end
    rows = ledger.fetch("rows").select { _1["site"].first == path }
    return unless rows.all? { _1["site"][1] == sha }
    matched = wanted.map do |site,targets|
      hits = rows.select { _1["site"] == site }
      return unless hits.one?
      hit = hits.first
      return unless hit["hold"] == [] && hit["candidates"]&.sort == targets.uniq.sort
      return unless targets.all? { hit["dependencies"]&.include?("body:#{_1}") }
      hit
    end
    claim.merge(dispatch:matched,parents:)
  end
end
