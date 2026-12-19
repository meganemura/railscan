# frozen_string_literal: true
require_relative "branch_writer"
require_relative "setter_bridge"
require_relative "uniform_contract"

module BranchLedger
  module_function

  # Reuse the byte-column ledger. A signature with a precise argument
  # requires independent subtyping evidence and is not consumed here.
  def derive(source,path,boot,ledger,contracts,revoke:[])
    return [] unless boot && contracts["boot"] == boot && ledger["boot"] == boot
    sha = Digest::SHA256.hexdigest(source)
    rows = ledger.fetch("rows").select { _1["site"].first == path }
    return [] unless rows.all? { _1["site"][1] == sha }
    parsed = Prism.parse(source)
    return [] unless parsed.success?
    hosts = parsed.value.statements.body.grep(Prism::ClassNode)
    hosts.flat_map do |host|
      next [] unless hosts.count { _1.constant_path.slice == host.constant_path.slice } == 1
      next [] unless Prism::ConstantReadNode === host.constant_path && Prism::StatementsNode === host.body
      owner = "::#{host.constant_path.slice}"
      host.body.body.grep(Prism::DefNode).reject(&:receiver).group_by(&:name).values.filter_map do |defs|
        next unless defs.one?
        fn = defs.first
        next unless Prism::StatementsNode === fn.body
        sites = {}
        UniformExit.leaves(fn.body).grep(Prism::CallNode).each do |node|
          site = UniformExit.shape(node.copy(receiver:nil))
          next unless site && !node.safe_navigation?
          contracts.fetch("methods").each do |target,entry|
            next unless entry["active"] == true && entry["id"] && target.end_with?("##{node.name}")
            hit = SetterBridge.match(rows,node,target) or next
            signatures = entry.fetch("signatures")
            next unless signatures.any? { UniformContract.covers?(_1,site) }
            results = signatures.map { RBS::Parser.parse_method_type(_1).type.return_type.to_s }.uniq
            next unless results.one?
            key = [owner,Digest::SHA256.hexdigest(fn.slice),boot,node.location.start_offset,node.location.end_offset,node.name]
            sites[key] = {complete:true,targets:[target],contract:entry,dispatch:hit,result:results.first}
          end
        end
        row = BranchWriter.derive(fn,owner,boot,sites) or next
        ids = ["boot","reload","unknown",sha,"body:#{owner}##{fn.name}"]
        sites.each_value { |s| ids.concat(s[:dispatch]["dependencies"]) << s[:contract]["id"] }
        row.merge(path:,digest:sha,dependencies:ids.uniq) if (ids & revoke).empty?
      end
    end
  rescue RBS::BaseError, KeyError
    []
  end
end
