# frozen_string_literal: true
require_relative "adapter_backflow"

# Paired agreement is necessary but cannot establish coverage of a union's block.
module BlockOriginCut
  module_function
  def classify(node,changes,path,parents)
    return unless Prism::BlockNode === node.block
    start = node.block.location.start_offset
    stop = node.block.location.end_offset
    changes.filter_map do |kind,items|
      items.filter_map do |key,before,after|
        file,left,right,_ = key
        next unless path==file && start<=left && right<=stop
        {kind:,key:,parents:,before:,after:,block:[start,stop],
          requires:"All parent alternatives must yield to this call or have explicit exclusion evidence. Never infer production coverage from agreement on a single adapter."}
      end
    end.flatten
  end
end

if $PROGRAM_NAME==__FILE__
  app,ledger,a,b,delta,out = ARGV
  data = JSON.parse(File.read(ledger))
  indexes = [a,b].map { ShortExits.index(_1) }
  changes = JSON.parse(File.read(delta)).fetch("changes")
  groups = []
  indexes.first.each_key do |path|
    src = File.read(File.join(app,path))
    raise unless data.fetch("factory_scan")[path]==Digest::SHA256.hexdigest(src)
    nodes = [Prism.parse(src).value]
    nodes.each { nodes.concat(_1.compact_child_nodes) }
    nodes.grep(Prism::CallNode).each do |node|
      next unless Prism::BlockNode === node.block
      witness = AdapterBackflow.dispatch(node,path,indexes) or next
      parents = witness[:call]["method_decls"]
      next unless parents.uniq.size>1 || witness[:call]["receiver_type"].to_s.include?(" | ")
      held = BlockOriginCut.classify(node,changes,path,parents)
      groups << {path:,witness:,held:} unless held.empty?
    end
  end
  keys = groups.flat_map { _1[:held].map { |h| h[:key] } }.uniq
  counts = changes.transform_values { |rows| rows.count { !keys.include?(_1.first) } }
  p [groups.size,keys.size,counts]
  File.write(out,JSON.generate({boot:data["boot"],groups:,counts:,reports:[a,b,delta].map { Digest::SHA256.file(_1).hexdigest }}))
end
