# frozen_string_literal: true
require "prism"
require "json"
require "digest"
require "fileutils"

module AffectedRowsExit
  module_function
  def witness(call,pairs)
    return unless Prism::CallNode === call && !call.safe_navigation? && !call.block
    site = [call.location.start_offset,call.location.end_offset,call.name.to_s]
    a,b = pairs[site]
    return unless a && b && a["kind"]=="typed" && a["method_decls"]&.one? &&
      a.values_at("method_decls","kind","return_type")==b.values_at("method_decls","kind","return_type")
    owner,sep,name = a["method_decls"].first.delete_prefix("::").partition(/[.#]/)
    return if sep.empty? || name != call.name.to_s
    {site:,dispatch:[owner,sep=="." ? "singleton" : "instance",name],observed:a["return_type"]}
  end

  def witness_for_transaction(node,pairs)
    return if node.block.parameters || node.safe_navigation?
    site = [node.location.start_offset,node.location.end_offset,"transaction"]
    a,b = pairs[site]
    return unless [a,b].all? { |r| r && r["kind"]=="typed" && r["method_decls"]==["::ActiveRecord::Transactions#transaction"] }
    {site:,dispatch:a["method_decls"],normal:"block result or nil on absorbed Rollback"}
  end

  def tail(fn,pairs,known)
    return unless Prism::StatementsNode === fn.body && (!fn.receiver || Prism::SelfNode === fn.receiver)
    return if fn.breadth_first_search { |n| %i[return_node break_node yield_node rescue_node ensure_node next_node retry_node redo_node].include?(n.type) }
    node = fn.body.body.last
    return unless Prism::CallNode === node
    transaction = nil
    guard = nil
    if node.name == :transaction && !node.receiver && !node.arguments && Prism::BlockNode === node.block
      transaction = witness_for_transaction(node,pairs) or return
      body = node.block.body
      return unless Prism::StatementsNode === body
      node = body.body.last
      if Prism::IfNode === node && !node.subsequent && node.statements
        guard = node.predicate.location.start_offset
        node = node.statements.body.last
      end
      return unless Prism::CallNode === node
    end
    comparison = node.name==:==

    if comparison
      return if node.block || node.safe_navigation? || node.arguments&.arguments&.size!=1 || !(Prism::IntegerNode === node.arguments.arguments.first)
      node = node.receiver
    end
    edge = witness(node,pairs) or return
    key = edge[:dispatch]
    if key.take(2)==["ActiveRecord::Relation","instance"] && %w[delete_all update_all].include?(key.last)
      return unless node.receiver && node.arguments&.arguments.to_a.size == (node.name==:delete_all ? 0 : 1)
      rule = "ordinary synchronous ActiveRecord::Relation affected row count"
    elsif known[key]=="::Integer"
      rule = "paired dispatch to previously established integer result"
    else
      return
    end
    type = comparison ? "bool" : "::Integer"
    return [type,{edges:[edge],rule:,comparison:}] unless transaction
    ["(#{type} | nil)",{edges:[transaction,edge],rule:,comparison:,guard:,
      assumes:"standard synchronous transaction; implicit else nil, no block replacement, raised exceptions are not normal returns"}]

  end
end

if $PROGRAM_NAME==__FILE__
  app,dir,ledger,aligned,out = ARGV
  data = JSON.parse(File.read(ledger))
  if ARGV[5]
    raise "boot" unless data.fetch("boot") == Digest::SHA256.file(ARGV[5]).hexdigest
    data["sources"] = JSON.parse(File.read(File.join(app,"sources.json")))
    raise "isolated input required" unless data.fetch("evidence").empty?
  end
  axioms = nil
  if ARGV[5]
    dml = data.fetch("dml")
    raise "contract boot" unless dml.fetch("boot")==data.fetch("boot")
    axioms = dml.fetch("contracts").to_h do |rule|
      [rule.fetch("name"),Digest::SHA256.hexdigest(JSON.generate([dml.fetch("rails"),rule]))]
    end
  end
  withdrawn = ENV.fetch("WITHDRAW_DML","").split(",")
  raise "unknown withdrawal" unless (withdrawn-%w[transaction update_all delete_all]).empty?
  files = {}
  candidates = []
  JSON.parse(File.read(aligned)).each do |row|
    path = row.fetch("path")
    next unless path.start_with?("app/models/") && path.end_with?(".rb")
    src = File.read(File.join(app,path))
    raise path unless row["sha"]==Digest::SHA256.hexdigest(src) && row["sha"]==data["sources"][path]
    next unless row["pairs"].map(&:first).uniq.size==row["pairs"].size
    pairs = row["pairs"].to_h { |k,a,b| [k,[a,b]] }
    rel = path.delete_prefix("app/models/").sub(/\.rb$/,".rbs")
    next unless File.file?(File.join(dir,rel))
    tree = Prism.parse(src)
    raise unless tree.success?
    mod = tree.value.statements.body.first
    next unless (Prism::ClassNode === mod || Prism::ModuleNode === mod) && Prism::StatementsNode === mod.body
    owner = mod.constant_path.slice
    groups = [[mod.body,false]]
    mod.body.body.grep(Prism::SingletonClassNode).each do |sc|
      groups << [sc.body,true] if Prism::SelfNode === sc.expression && Prism::StatementsNode === sc.body
    end
    groups.each do |body,single|
      body.body.grep(Prism::DefNode).each do |fn|
        next if single && fn.receiver
        key = [owner,single || fn.receiver ? "singleton" : "instance",fn.name.to_s]
        candidates << [key,fn,pairs,path,rel]
      end
    end
  end
  known = {}
  unique = candidates.group_by(&:first).values.select(&:one?).map(&:first)
  loop do
    pending = {}
    unique.each do |key,fn,pairs,path,rel|
      next if known.key?(key)
      type,proof = AffectedRowsExit.tail(fn,pairs,known)
      next unless type
      next if proof[:edges].size>1 && withdrawn.include?("transaction")
      edge = proof[:edges].last
      target = edge.fetch(:dispatch)
      if target.first=="ActiveRecord::Relation"
        next if withdrawn.include?(target.last)
        if axioms
          next unless edge[:observed]=="::Integer" && axioms.key?(target.last)
          proof[:axiom] = axioms.fetch(target.last)
        end
      else
        proof[:depends_on] = target
      end
      sig = files[rel] || File.read(File.join(dir,rel))
      next unless sig.lines[1].match?(/^(class|module) ::#{Regexp.escape(key.first)}(?: |$)/)
      prefix = key[1]=="singleton" ? "self." : ""
      lines = sig.lines.map(&:chomp).select { _1.match?(/^  (?:private )?def #{Regexp.escape(prefix+key.last)}: .* -> untyped$/) }
      next unless lines.one?
      old = lines.first
      # Generated _Record interfaces and sibling declarations share the file.
      # Restrict edits to the first, already owner-checked declaration.
      member = sig.lines.find_index { _1.chomp == old }
      boundary = sig.lines.find_index { _1.chomp == "end" }
      next unless member && boundary && member < boundary
      entry = data["evidence"].find { _1["key"]==key }
      unless entry
        entry = {"key"=>key,"boot"=>data["boot"],"before"=>old,"after"=>old,"origin"=>{}}
        data["evidence"] << entry
      end
      raise unless old.end_with?(entry["after"])
      fresh = old.delete_suffix("untyped")+type
      files[rel] = sig.sub(old) { fresh }
      entry["after"] = entry["after"].delete_suffix("untyped")+type
      entry["origin"]["affected_rows"] = proof.merge(path:,source:data["sources"][path],
        assumes:"standard Rails synchronous DML, adapter count Integer, ordinary Integer comparison. Revoke on receiver, adapter, early exit or lookup changes; no nonlocal flow from external blocks.")
      pending[key] = type
      p [key,type]
    end
    break if pending.empty?
    known.merge!(pending)
  end
  raise if (files.empty? && withdrawn.empty?) || File.exist?(out)
  data["withdrawn"] = withdrawn unless withdrawn.empty?
  FileUtils.mkdir_p(out)
  files.each do |rel,sig|
    FileUtils.mkdir_p(File.dirname(File.join(out,rel)))
    File.write(File.join(out,rel),sig)
  end
  File.write(out+".json",JSON.generate(data))
end
