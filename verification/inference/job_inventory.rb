# frozen_string_literal: true
# Run with the selected checker on an isolated, already generated workspace.
# No Rails boot, queue operation, source or signature rewrite.
require "sigfactory"
require File.expand_path("verification/derive/inventory")

module DeliveryDomains
  module_function

  def input(type,models)
    return if type.nil?
    return type if models.include?(type)
    type if %w[::Integer ::Float ::String true false bool nil].include?(type)
  end

  def derive(params,calls,models)
    return Array.new(params.length) if calls.empty?
    return Array.new(params.length) unless params.all? { Prism::RequiredParameterNode === _1 }
    return Array.new(params.length) unless calls.all? do |c|
      c.name == "perform_later" && !c.spread && c.keywords.empty? && c.arguments.length == params.length &&
        c.kind == "typed" && c.reached == ["::ActiveJob::Enqueuing::ClassMethods#perform_later"]
    end
    params.each_index.map do |i|
      types = calls.map { |c| input(c.arguments[i].last,models) }.uniq
      next if types.include?(nil) || types == ["nil"]
      types.sort.join(" | ")
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root,out = ARGV
  root = File.realpath(root)
  raise if File.exist?(out)
  project, = Sigfactory::CLI.new(root:root).send(:prepare,frozen:true)
  raise "missing or stale baseline" unless project
  paths = project.checked_files
  diagnostics = project.diagnostics.map { |d,_| d.to_s.gsub(root,".") }.sort
  calls = project.calls(paths).select { %w[perform_later perform_now perform perform_all_later].include?(_1.name) }
  results = project.results(paths)
  facts = JSON.parse(File.read("#{root}/.sigfactory/facts.json"))
  decisions = JSON.parse(File.read("#{root}/.sigfactory/results.json")).fetch("methods")
  models = facts.fetch("models").map { "::#{_1.fetch('name')}" }
  all = Inventory.measure(root,"#{root}/sig/sigfactory")
  missing = all.map { _1[:path] }.uniq - paths
  failed = project.failed.map(&:to_s)
  rows = all.select { _1[:key].last == :perform }.map do |r|
    owner,kind,_ = r[:key]
    node = r[:node]
    params = node.parameters&.compact_child_nodes || []
    baseline = r[:types]&.dup || Array.new(params.size+1)
    member = r[:member]
    baseline[-2] = member.overloads.first.method_type.block&.location&.source if r[:block] && member
    reasons = decisions.select { _1["owner"] == owner && _1["name"] == "perform" && _1["singleton"] == (kind == :singleton) }
    override = reasons.one? && reasons.first["reason"].to_s.include?("ActiveJob::Execution#perform")
    known,open_calls = [],[]
    calls.each do |c|
      receiver = c.receiver_type.to_s[/\Asingleton\((::[\w:]+)\)\z/,1]
      if receiver == owner
        known << c
      elsif c.name == "perform_all_later" || (!receiver && (c.receiver_type == owner || !models.include?(c.receiver_type) && !c.receiver_type.to_s.match?(/\A::[\w:]+\z/)))
        open_calls << c
      end
    end
    ready = member && override && kind == :instance && failed.empty? && missing.empty?
    proposed = DeliveryDomains.derive(params,known,models)
    before = baseline.dup
    after = before.dup
    held = []
    if ready && open_calls.empty?
      proposed.each_with_index do |type,i|
        next unless type && before[i] == "untyped"
        after[i] = type
        held << i
      end
    end
    bodies = results.select { _1.owner == owner && _1.name == "perform" && !_1.singleton && _1.path == r[:path] && _1.line == node.location.start_line }
    if ready && before.last == "untyped" && bodies.one? && bodies.first.returns.empty?
      type = bodies.first.body.to_s
      if type.match?(/\A(?:::([A-Z]\w*)(?:::[A-Z]\w*)*|true|false|nil|bool|::Array\[::[\w:]+\])\z/) && Inventory.concrete?(type)
        after[-1] = type
      end
    end
    unknown = before.dup
    unknown[-1] = after.last
    if ready && open_calls.empty? && !known.empty?
      injected = known.first.with(arguments:params.map { ["send","untyped"] })
      recomputed = DeliveryDomains.derive(params,known+[injected],models)
      recomputed.each_with_index { |type,i| unknown[i] = type if type && before[i] == "untyped" }
    end
    raise "failed retraction" if held.any? { unknown[_1] != before[_1] }
    declarations = {}
    if member
      mt = member.overloads.first.method_type
      {after:after,unknown:unknown}.each do |scenario,types|
        loc = member.location
        text = loc.source.dup
        edits = []
        if types.last != before.last
          edits << [mt.type.return_type.location,types.last]
        end
        params.each_index do |i|
          next if types[i] == before[i]
          edits << [mt.type.required_positionals.fetch(i).type.location,"(#{types[i]})"]
        end
        edits.sort_by { _1.first.start_pos }.reverse_each do |span,type|
          raise unless span.source == "untyped"
          text[(span.start_pos-loc.start_pos)...(span.end_pos-loc.start_pos)] = type
        end
        RBS::Parser.parse_signature("class ReportOnly\n  #{text}\nend") unless edits.empty?
        declarations[scenario] = text
      end
    end
    {owner:,kind:,path:r[:path],sha:r[:sha],line:r[:site].first,def_byte:node.name_loc.start_offset,
     offsets:params.map { _1.location.start_offset }+[nil],parameters:params.map { [_1.class.name,_1.respond_to?(:name) ? _1.name : nil] },
     status:r[:status],declarations:,before:,after:,unknown:,override:,reasons:,body:bodies.map(&:to_h),
     observed:proposed,producers:known.map(&:to_h),unresolved:open_calls.map(&:to_h),withdrawn:held,
     historical:"unknown",external:"unknown",verified:false}
  end
  summary = %i[before after unknown].to_h do |scenario|
    counts = rows.map { |r| r[scenario].map { |t| t && Inventory.concrete?(t) ? 1 : 0 } }
    [scenario,{arguments:counts.sum { _1[0...-1].sum },returns:counts.sum(&:last),
      methods:counts.map { |a| a.sum.zero? ? :none : a.sum == a.size ? :full : :partial }.tally}]
  end
  info = {verified:false,checker:project.class.name,summary:,methods:rows.length,arguments:rows.sum { _1[:parameters].size },
    parent_holds:rows.count { _1[:override] },missing:,failed:,diagnostics:,rows:,
    requires:["all external and historical deliveries conform to the proposed input domains",
      "standard synchronous body analysis, every open expression respects its checker contract, stable method lookup",
      "ordinary ActiveJob and serializers including GlobalID, no subclass delivery or custom dispatch"],
    unknown:"counterfactual open producer removes every input proposal; body candidates use baseline only, no proposal fed back"}
  File.open(out,"wx") { _1.write(JSON.pretty_generate(info)) }
  p info.slice(:methods,:arguments,:parent_holds,:summary)
end
