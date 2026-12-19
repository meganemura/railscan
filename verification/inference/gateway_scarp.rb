# frozen_string_literal: true
# A separate conditional projection for Scarp. Never modify the call
# reports, explicit returns, diagnostics or downstream rejection checks.
require_relative "exit_gateway"
module GatewayScarp
  include ExitGateway

  def scarp_edge(node, count, calls, owner, table)
    rows = calls[[range_of(node),node.children[1].to_s]]
    return unless rows&.one?
    entry = rows.first
    target = "#{owner}##{node.children[1]}"
    return unless entry["kind"] == "typed" && entry["method_decls"] == [target]
    return unless entry.fetch("arguments",[]).size == count
    return unless entry["keywords"] == {} && entry["keyword_splats"] == []
    sig = table[[owner,node.children[1]]] or return
    m = RBS::Parser.parse_method_type(sig)
    type = GatewayBoot.positional_result(m,count) or return
    return unless type == entry["return_type"]
    [target,sig,type,entry["receiver_type"],range_of(node)]
  end

  def scarp_proof(body, calls, table, host)
    return unless body && %i[begin send].include?(body.type) && simple_gateway?(body)
    tail = body.type == :begin ? body.children.last : body
    return unless tail.type == :send
    get,selector,*args = tail.children
    return unless selector.to_s.match?(/\A[a-z_]\w*[!?]?\z/) && !args.empty?
    return if args.any? { %i[splat kwargs block_pass forwarded_args].include?(_1.type) }
    if get
      return unless get.type == :send && get.children.size == 2 && !get.children.first
      owner = GatewayBoot.getters(table)[get.children[1]] or return
      first = scarp_edge(get,0,calls,owner,table) or return
      return unless first[3] == "self"
      owner = first[2]
    else
      owner = GatewayBoot.direct(table,selector) or return
    end
    return unless GatewayAxioms.compatible?(owner,selector,args)
    last = scarp_edge(tail,args.size,calls,owner,table) or return
    return unless last[3] == (first ? owner : "self")
    return if get && table.coverage.direct_only?(owner,selector)
    origin = first ? first.first.split("#").first : owner
    cover = table.coverage.check(host, get ? get.children[1] : selector, origin) or return
    cover = cover.merge(axioms:table.axioms.fetch([owner,selector],[])) if table.axioms
    {coverage:cover,source:Digest::SHA256.hexdigest(body.loc.expression.source),dispatch:[first,last].compact,result:last[2],
     assumes:"Complete boot dispatch, no overload extensions or redefinition. Normal exits only."}
  end

  def results(paths = [])
    rows = super
    table = Thread.current[:gateway_table]
    return rows unless table
    files = files_with_results
    by_path = {}
    rows.map do |row|
      next row unless row.body == "untyped" && !row.singleton && !row.built && files.key?(row.path)
      defs,calls = by_path[row.path] ||= begin
        root,parents = tree(row.path)
        nodes = [root,*parents.keys].compact.select { _1.type == :def }
        entries = files.fetch(row.path).fetch("calls",[]).reject { _1["built"] }
        [nodes.group_by { [_1.location.line,_1.children.first.to_s] },
         entries.group_by { [range_in(_1),_1["method_name"]] }]
      end
      matching = defs[[row.line,row.name]]
      next row unless matching&.one?
      proof = scarp_proof(matching.first.children.last,calls,table,row.owner)
      next row unless proof
      File.open(Thread.current[:gateway_log],"a") do |f|
        f.puts JSON.generate(proof.merge(boot:Thread.current[:gateway_boot],owner:row.owner,name:row.name,path:row.path))
      end
      row.with(body:proof[:result])
    end
  end
end
