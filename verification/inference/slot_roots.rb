# frozen_string_literal: true
# Diagnostic grouping only. Reachability and candidate root counts are not proofs.
require File.expand_path("verification/derive/inventory")
module SlotRoots
  module_function
  def reason(r,i,by_name)
    owner,kind,name = r[:key]
    return r[:status].to_s unless r[:types]
    if i < r[:params].size
      calls = by_name.fetch(name == :initialize ? "new" : name.to_s,[])
      decl = name == :initialize ? "#{owner}.new" : "#{owner}#{kind == :instance ? '#' : '.'}#{name}"
      known = calls.count { |_,k,d,_| k == "typed" && d == [decl] }
      return "arg:no observed caller" if calls.empty?
      return "arg:unresolved same name" if calls.any? { |_,k,d,_| k != "typed" || !d&.one? }
      return "arg:foreign only" if known.zero?
      return "arg:multiple owners" if known != calls.size
      return "arg:unique target"
    end
    body = r[:node].body
    return "return:#{body&.type || :empty}" unless Prism::StatementsNode === body
    tail = body.body.last
    return "return:#{tail.type}" unless Prism::CallNode === tail
    loc = tail.location
    hits = by_name.fetch(tail.name.to_s,[]).select do |(path,start,finish,_),*|
      path == r[:path] && start.values_at("line","column") == [loc.start_line,loc.start_character_column] &&
        finish.values_at("line","column") == [loc.end_line,loc.end_character_column]
    end
    return "call:missing or ambiguous" unless hits.one?
    _,status,_,type = hits.first
    return "call:dispatch" unless status == "typed"
    type && Inventory.concrete?(type) ? "call:concrete tail" : "call:result"
  end

  def build(root,dir)
    report = JSON.parse(File.read("#{dir}/report.json"))
    raise "unstable" unless report["state"] == report["updated"]
    raise "facts" unless report["facts_sha"] == Digest::SHA256.file("#{root}/.sigfactory/facts.json").hexdigest
    rows = Inventory.measure(root,"#{dir}/sig")
    raise "population" unless JSON.parse(JSON.generate(Inventory.summary(rows))) == report["summary"]
    raise "source" unless rows.to_h { [_1[:path],_1[:sha]] } == report["sources"]
    by_name = report["positions"].group_by { _1.first.last }
    slots = rows.flat_map do |row|
      Array.new(row[:slots]) do |i|
        type = row[:types]&.fetch(i)
        why = type && Inventory.concrete?(type) ? "derived" : reason(row,i,by_name)
        {key:row[:key],source:row.values_at(:path,:sha,:site),ordinal:i,type:,why:}
      end
    end
    counts = slots.map { _1[:why] }.tally
    raise "slot mismatch" unless counts.values.sum == report.dig("summary","slots") &&
      counts.fetch("derived",0) == report.dig("summary","typed")
    {summary:report["summary"],counts:,slots:,verified:false}
  end
end
if $PROGRAM_NAME == __FILE__
  data = SlotRoots.build(*ARGV.take(2))
  File.open(ARGV.fetch(2),"wx") { _1.puts JSON.pretty_generate(data) }
  p data[:counts]
end
