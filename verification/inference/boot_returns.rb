# frozen_string_literal: true
require "digest"
require "json"
require "prism"
require_relative "short_exits"
require_relative "yield_result"
require_relative "reader_maps"
require_relative "parallel_inputs"
require_relative "lock_yield"
require_relative "private_flow"
require_relative "fresh_delegate"
require_relative "host_projection"
require_relative "branch_parameters"
require_relative "guard_nil"
root,full,counter,out = ARGV
require File.expand_path(counter)
Dir.mkdir(out)
bytes = File.binread("#{full}/facts.json")
boot = Digest::SHA256.hexdigest(bytes)
facts = JSON.parse(bytes)
spaces = facts.fetch("namespaces").group_by { _1["name"] }
base = ModelCoverage.index("#{full}/sig/sigfactory")
rows = ModelCoverage.scan(root,base,{})
sources = Dir["#{root}/app/**/*.rb"].sort.to_h do |path|
  tree = Prism.parse_file(path)
  raise path unless tree.success?
  nodes = [tree.value]
  nodes.each { nodes.concat(_1.compact_child_nodes) }
  [path.delete_prefix("#{root}/"),nodes]
end
all = sources.values.flatten(1)
evidence = []
counts = Hash.new(0)
changes = Hash.new { |h,k| h[k] = [] }
reports = ARGV.drop(4).take(2)
projection_reports = ARGV.drop(6)
projection_indexes = projection_reports.map { ShortExits.index(_1) }
if reports.any?
  raise "expected Scarp and Steep baselines" unless reports.size == 2
  inputs = facts.fetch("inputs").fetch("files")
  sources.each_key do |path|
    raise "source mismatch #{path}" unless inputs.fetch(path) == Digest::SHA256.file("#{root}/#{path}").hexdigest
  end
end
indexes = reports.map { ShortExits.index(_1) }
report_ids = reports.map { Digest::SHA256.file(_1).hexdigest }
rows.each do |row|
  counts[:all] += 1
  owner,kind,name = key = row[:key]
  next unless spaces[owner]&.one?
  ns = spaces[owner].first
  next unless ns["defined_methods"].count { _1["singleton"] == (kind == "singleton") && _1["name"] == name } == 1
  defs = sources.fetch(row[:file]).grep(Prism::DefNode).select { _1.location.start_line == row[:line] && _1.name.to_s == name }
  next unless defs.one?
  fn = defs.first
  next unless Prism::StatementsNode === fn.body
  tail = fn.body.body.last
  counts[:matched] += 1
  counts[:projection] += 1 if ParameterProjection.derive(fn)
  if Prism::IfNode === tail || Prism::UnlessNode === tail
    expr = tail.statements&.body&.last
    if expr && GuardNil.derive(fn,boot:,raises:{expr.location.start_offset=>{boot:,sha:Digest::SHA256.hexdigest(fn.slice),hold:[],owners:["Kernel"]}})
      counts[:guard] += 1
      counts[:guard_new] += 1 if row[:before] == :unknown_return
    end
  end
  next unless row[:before] == :unknown_return
  type = nil
  origin = nil
  if (yielded = YieldResult.derive(fn))
    next if ENV["REVOKE"] == "yield"
    origin = yielded
    type = "Result"
  elsif (short = ShortExits.derive(fn,row[:file],owner,kind,indexes))
    next if ENV["REVOKE"] == "short"
    origin = short.merge(reports:report_ids)
    type = short[:type]
  elsif kind != "instance" || fn.receiver
    next
  elsif (branch = BranchParameters.derive(fn,owner,sources.fetch(row[:file]),spaces))
    origin = branch
    type = branch[:types].one? ? branch[:types].first : "(#{branch[:types].join(' | ')})"
  elsif Prism::InstanceVariableReadNode === tail && fn.body.body.one?
    field = tail.name
    writes = all.select { _1.respond_to?(:name) && _1.name == field && !(Prism::InstanceVariableReadNode === _1) }
    next if writes.empty? || !writes.all? { Prism::InstanceVariableWriteNode === _1 && %i[true_node false_node].include?(_1.value.type) }
    next if all.any? { Prism::CallNode === _1 && _1.arguments&.arguments&.any? { |a| Prism::SymbolNode === a && [field.to_s,field.to_s.delete_prefix("@")].include?(a.unescaped) } }
    next if spaces.values.flatten.any? { |s| s["defined_methods"].any? { _1["name"] == "#{field.to_s.delete_prefix('@')}=" } }
    type = "bool?"
    origin = {field:,writes:writes.map { [_1.location.start_line,_1.slice,Digest::SHA256.hexdigest(_1.location.source_lines.join)] },
      assumes:"closed application writes including callbacks, no dynamic writers, initial nil"}
  elsif Prism::LocalVariableReadNode === tail
    writes = fn.body.body[0...-1].grep(Prism::LocalVariableWriteNode).select { _1.name == tail.name }
    next unless writes.one?
    write = writes.first
    next if fn.body.breadth_first_search do |n|
      %i[return_node begin_node block_node yield_node lambda_node def_node].include?(n.type) ||
        (n.respond_to?(:name) && n.name == tail.name && !n.equal?(write) && !(Prism::LocalVariableReadNode === n))
    end
    cmp = write.value
    next unless Prism::CallNode === cmp && cmp.name == :== && !cmp.safe_navigation? && !cmp.block
    update = cmp.receiver
    next unless Prism::CallNode === update && update.name == :update_all && !update.safe_navigation? && !update.block
    scope = update.receiver
    next unless Prism::CallNode === scope && scope.name == :where && !scope.safe_navigation? && !scope.block
    receiver = scope.receiver
    next unless Prism::CallNode === receiver && receiver.name == :class && Prism::SelfNode === receiver.receiver
    next unless facts["models"].one? { _1["name"] == owner }
    type = "bool"
    origin = {assignment:write.location.start_offset,read:tail.location.start_offset,
      assumes:"standard self.class.where returns Relation, update_all returns Integer, Integer#== returns bool, no reflective local mutation"}
  end
  next unless type
  next if !origin[:hit] && !origin[:signature] && ENV["REVOKE"] == (origin[:types] ? "branches" : origin[:field] ? "writes" : "update_all")
  member = base.fetch(key).first
  before = member.overloads.first.method_type.to_s
  next unless before.end_with?(" -> untyped")
  next if origin[:signature] && origin[:before] != before
  after = origin[:signature] || before.delete_suffix("untyped")+type
  if origin[:parameter]
    prefix = "(untyped #{origin[:parameter]}"
    next unless after.start_with?(prefix)
    after = "[Input] (Input #{origin[:parameter]}" + after.delete_prefix(prefix)
  end
  changes[[ns["kind"],owner]] << "#{member.visibility == :private ? 'private ' : ''}def #{kind == "singleton" ? "self." : ""}#{name}: #{after}"
  evidence << {key:,boot:,source:Digest::SHA256.hexdigest(fn.slice),before:,after:,origin:,verified:false}
end
unless ENV["REVOKE"] == "hosts"
  rows.each do |row|
    owner,kind,name = key = row[:key]
    next unless kind == "instance" && row[:before] == :unknown_return && spaces[owner]&.one?
    next if evidence.any? { _1[:key] == key }
    defs = sources.fetch(row[:file]).grep(Prism::DefNode).select { _1.location.start_line == row[:line] && _1.name.to_s == name }
    next unless defs.one? && Prism::StatementsNode === defs.first.body
    fn = defs.first
    origin = HostProjection.derive(fn,owner,spaces,facts["models"],evidence)
    next unless origin
    member = base.fetch(key).first
    before = member.overloads.first.method_type.to_s
    next unless before.end_with?(" -> untyped")
    after = before.delete_suffix("untyped")+HostProjection.result(origin)
    changes[[spaces[owner].first["kind"],owner]] << "#{member.visibility == :private ? 'private ' : ''}def #{name}: #{after}"
    evidence << {key:,boot:,source:Digest::SHA256.hexdigest(fn.slice),before:,after:,origin:,verified:false}
  end
end
unless ENV["REVOKE"] == "private"
  PrivateFlow.solve(rows,sources,base,indexes).each do |key,trace|
    owner,_,name = key
    next unless spaces[owner]&.one? && !evidence.any? { _1[:key] == key }
    member = base.fetch(key).first
    before = member.overloads.first.method_type.to_s
    next unless before.match?(/\A\(untyped #{Regexp.escape(trace[:param].to_s)}[,)]/)
    after = before.sub("(untyped ", "(#{trace[:type]} ")
    if trace[:array_exit] && after.end_with?(" -> untyped")
      after = after.delete_suffix("untyped")+trace[:array_exit][:result]
    end
    if (projection = trace[:projection]) && after.end_with?(" -> untyped")
      row = rows.find { _1[:key] == key }
      fn = sources.fetch(row[:file]).grep(Prism::DefNode).find { _1.location.start_line == row[:line] && _1.name.to_s == name }
      fresh = FreshDelegate.derive(fn,projection,sources,facts["models"]) unless ENV["REVOKE"] == "fresh"
      trace[:candidate] = fresh if fresh
      if fresh && ENV["TRY_FRESH"] == "1" && ENV["TRY_NULLABLE"] != "1"
        trace[:fresh] = fresh
        after = after.delete_suffix("untyped")+"::"+fresh[:target]
      elsif !projection[:result].end_with?("?") || ENV["TRY_NULLABLE"] == "1"
        after = after.delete_suffix("untyped")+projection[:result]
      end
    end
    changes[[spaces[owner].first["kind"],owner]] << "private def self.#{name}: #{after}"
    evidence << {key:,boot:,before:,after:,origin:trace.merge(reports:report_ids),verified:false}
  end
end
BlockExit.forward(rows,sources,base,evidence) do |key,fn,origin|
  owner,_,name = key
  next unless spaces[owner]&.one?
  member = base.fetch(key).first
  next unless member.overloads.one?
  before = member.overloads.first.method_type.to_s
  next unless before.end_with?(" -> untyped")
  after = before.delete_suffix("untyped")+origin[:array_exit][:result]
  changes[[spaces[owner].first["kind"],owner]] << "#{member.visibility == :private ? 'private ' : ''}def self.#{name}: #{after}"
  evidence << {key:,boot:,source:Digest::SHA256.hexdigest(fn.slice),before:,after:,origin:,verified:false}
end
unless ENV["REVOKE"] == "lock"
  locks = {}
  [:project,:callback].each do |mode|
    rows.each do |row|
      owner,kind,name = key = row[:key]
      next unless row[:before] == :unknown_return && kind == "instance" && spaces[owner]&.one?
      next if evidence.any? { _1[:key] == key }
      member = base.fetch(key).first
      before = member.overloads.first.method_type.to_s
      next unless member.visibility == :private && before == "() ?{ (?) -> untyped } -> untyped"
      defs = sources.fetch(row[:file]).grep(Prism::DefNode).select { _1.location.start_line == row[:line] && _1.name.to_s == name }
      next unless defs.one?
      fn = defs.first
      link = LockYield.public_send(mode,fn)
      next unless link
      if mode == :project
        hosts = LockYield.bind(owner,link,row[:file],sources,facts)
        next unless hosts
        origin = {hosts:,reader:link,assumes:"recorded hosts only; macro dispatch and generated parent unchanged, held association may be nil (raises before yield), standard AR with_lock and transaction, rollback nil, no other nonlocal exit"}
        locks[[owner,name]] = key
      else
        dependency = locks[[owner,link]]
        next unless dependency
        origin = {dependency:,assumes:"unchanged private dispatch and final zero-argument yield; normal completion or rollback"}
      end
      after = "[Result] () ?{ () -> Result } -> Result?"
      changes[[spaces[owner].first["kind"],owner]] << "private def #{name}: #{after}"
      evidence << {key:,boot:,source:Digest::SHA256.hexdigest(fn.slice),before:,after:,origin:,verified:false}
    end
  end
  unless ENV["REVOKE"] == "guarded"
    rows.each do |row|
      owner,kind,name = key = row[:key]
      next unless kind == "instance" && row[:before] == :unknown_return && locks.keys.any? { _1.first == owner }
      next if evidence.any? { _1[:key] == key }
      defs = sources.fetch(row[:file]).grep(Prism::DefNode).select { _1.location.start_line == row[:line] && _1.name.to_s == name }
      next unless defs.one?
      fn = defs.first
      origin = LockYield.guarded(fn,owner,base)
      next unless origin && (target = locks[[owner,origin[:wrapper]]])
      member = base.fetch(key).first
      before = member.overloads.first.method_type.to_s
      next unless before.end_with?(" -> untyped")
      after = before.delete_suffix("untyped")+origin[:result]
      changes[[spaces[owner].first["kind"],owner]] << "#{member.visibility == :private ? 'private ' : ''}def #{name}: #{after}"
      evidence << {key:,boot:,source:Digest::SHA256.hexdigest(fn.slice),before:,after:,origin:origin.merge(dependency:target),verified:false}
    end
  end
end
unless ENV["REVOKE"] == "tuple"
  ParallelInputs.solve(rows,sources,base,indexes).each do |key,trace|
    owner,_,name = key
    next unless spaces[owner]&.one? && evidence.none? { _1[:key] == key }
    if trace[:after].end_with?(" -> ::Array[untyped]") && ENV["REVOKE"] != "array"
      row = rows.find { _1[:key] == key }
      fn = sources.fetch(row[:file]).grep(Prism::DefNode).find { _1.location.start_line == row[:line] && _1.name.to_s == name }
      if fn && (projection = ParallelInputs.array_result(fn,row[:file],projection_indexes,trace[:edges].first[:members]))
        trace[:projection] = projection.merge(reports:projection_reports.map { Digest::SHA256.file(_1).hexdigest })
        trace[:after] = trace[:after].delete_suffix("::Array[untyped]")+projection[:result]
      end
    end
    changes[[spaces[owner].first["kind"],owner]] << "private def #{name}: #{trace[:after]}"
    evidence << {key:,boot:,before:trace[:before],after:trace[:after],origin:trace.merge(reports:report_ids),verified:false}
  end
end
unless ENV["REVOKE"] == "reader_maps"
  sources.each do |path,nodes|
    nodes.grep(Prism::ClassNode).each do |klass|
      owner = klass.constant_path.slice
      next unless spaces[owner]&.one? && rows.any? { _1[:file] == path && _1[:key].first == owner }
      ReaderMaps.infer(klass).each do |method,(type,source,shape)|
        key = [owner,"instance",method.to_s]
        next if evidence.any? { _1[:key] == key }
        next unless base[key]&.one? && base[key].first.overloads.one?
        member = base[key].first
        before = member.overloads.first.method_type.to_s
        next unless before.end_with?(" -> untyped")
        after = before.delete_suffix("untyped")+type
        changes[[spaces[owner].first["kind"],owner]] << "#{member.visibility == :private ? 'private ' : ''}def #{method}: #{after}"
        origin = {path:,source:,shape:,assumes:"normal initialization, stable reader, standard to_s and Array.map, no replacement of array; element mutation allowed"}
        evidence << {key:,boot:,before:,after:,origin:,verified:false}
      end
    end
  end
end
sig = changes.map { |(kind,owner),lines| "#{kind} ::#{owner}\n  #{lines.join("\n  ")}\nend" }.join("\n")
File.write("#{out}/returns.rbs",sig+"\n")
File.write("#{out}/evidence.json",JSON.pretty_generate({boot:,sources:sources.keys.to_h { [_1,Digest::SHA256.file("#{root}/#{_1}").hexdigest] },evidence:}))
after = ModelCoverage.scan(root,base,ModelCoverage.index(out))
raise unless rows.map { _1[:key] } == after.map { _1[:key] }
puts sig
p counts
p [rows.size,rows.map { _1[:before] }.tally,after.map { _1[:after] }.tally]
