# frozen_string_literal: true
require_relative "paired_rendering"
require "digest"

# Audit only. Preserve all raw diagnostics and positions with their digests.
if $PROGRAM_NAME==__FILE__
  report,coverage,out = ARGV
  data = JSON.parse(File.read(report))
  held = JSON.parse(File.read(coverage)).fetch("proof").select { _1.fetch("hold") }
  keys = held.map { _1["key"] }
  events = data["changes"].fetch("result")
  raise unless (keys-events.map(&:first)).empty? && data["unmatched_after"]==data["unmatched_before"]
  credit = events.reject { keys.include?(_1.first) }
  review = data["changes"].fetch("review",[]).map do |key,old,new_rows|
    tag = if old.zip(new_rows).all? { |x,y| x.take(2)==y.take(2) && PairedRendering.uri_union(x.last)==PairedRendering.uri_union(y.last) }
      :uri_order
    elsif old.all? { _1==["untyped",nil,"untyped"] } && new_rows.uniq.one? && new_rows.all? { |kind,decl,t| kind=="typed" && decl&.any? && t!="untyped" && t.include?("untyped") }
      :nested_unknown
    else
      raise key.inspect
    end
    [key,tag]
  end
  diagnostics = data["diagnostics"].map do |d|
    rows = d.fetch("raw").group_by { |p,e,_| [p,e["start"],e["end"],e["code"]] }
    notes = rows.map do |key,group|
      raise unless group.map(&:last).sort==[-1,1]
      pair = group.sort_by(&:last).map { _1[1] }
      if pair.none? { _1.key?("header") }
        pair = pair.map { _1.merge("header"=>_1.fetch("message")) }
      end
      tag = PairedRendering.explain(*pair) or raise key.inspect
      [key,tag]
    end
    vars = notes.map(&:last).select { _1.first==:variable }.uniq
    raise unless [1,2].all? { |i| vars.map { _1[i] }.uniq.size==vars.size }
    notes
  end
  p [credit.size,keys.size,review.map(&:last),diagnostics.map { |a| a.map { _1.last.first }.tally }]
  File.write(out,JSON.generate({sources:[report,coverage].map { Digest::SHA256.file(_1).hexdigest },
    credit:,held:,review:,diagnostics:,unmatched:data["unmatched_after"]}))
end
