# frozen_string_literal: true
require "json"
# Annotate exact pairs. Never remove original records.
module PairedRendering
  module_function
  def uri_union(text)
    text.gsub(/\((?:::URI::\w+ \| )+::URI::\w+\)/) do |group|
      "("+group[1...-1].split(" | ").sort.join(" | ")+")"
    end
  end

  def explain(left,right)
    fields = %w[header message]
    return unless left.except(*fields)==right.except(*fields)
    a,b = [left,right].map { |x| x.values_at(*fields) }
    return if a==b || !(a+b).all? { String === _1 }
    if left["code"]=="Ruby::BlockTypeMismatch"
      ids = [a,b].map { |parts| parts.flat_map { _1.scan(/T\(\d+\)/) }.uniq }
      return unless ids.all?(&:one?) && ids.uniq.size==2
      return [:variable,*ids.flatten] if a.map { _1.gsub(ids.first.first,ids.last.first) }==b
    elsif left["code"]=="Ruby::NoMethod"
      return [:uri_order] if a.map { uri_union(_1) }==b.map { uri_union(_1) }
    end
    nil
  end
end
if $PROGRAM_NAME==__FILE__
  audit = JSON.parse(File.read(ARGV.fetch(0)))
  pairs = audit["diagnostics"].first["raw"].group_by { |path,x,_| [path,x["start"],x["end"],x["code"]] }
  annotated = pairs.map do |k,rows|
    raise unless rows.map(&:last).sort==[-1,1]
    note = PairedRendering.explain(*rows.sort_by(&:last).map { _1[1] }) or raise
    [k,note]
  end
  variables = annotated.map(&:last).select { _1.first==:variable }
  raise unless variables.map { _1[1] }.uniq.size==variables.map { _1[2] }.uniq.size &&
    variables.uniq.size==variables.map { _1[1] }.uniq.size
  audit["changes"].fetch("review",[]).each do |_,before,after|
    raise unless before.zip(after).all? { |x,y| x.take(2)==y.take(2) && PairedRendering.uri_union(x.last)==PairedRendering.uri_union(y.last) }
  end
  puts JSON.generate(annotated)
end
