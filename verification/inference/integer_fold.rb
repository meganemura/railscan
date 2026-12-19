# frozen_string_literal: true
require "fileutils"
require File.expand_path("verification/derive/inventory")
app,root,out = ARGV
reports = %w[scarp steep].map { JSON.parse(File.read("#{root}/#{_1}.json")).last }
raise unless reports.all? { _1["entries"].empty? }
source = "#{root}/operation"
rows = Inventory.measure(app,"#{source}/sig")
def evidence(reports,path,node)
  l = node.location
  id = [path,{"line"=>l.start_line,"column"=>l.start_character_column},
        {"line"=>l.end_line,"column"=>l.end_character_column},node.name.to_s]
  reports.map do |r|
    hits = r["calls"].zip(r["expressions"]).select { |c,_| c.first == id }
    return unless hits.one? && hits.first.first[1] == "typed"
    hits.first
  end
end
ledger = rows.filter_map do |row|
  node = row[:node]
  next unless node.body
  calls = []
  node.body.breadth_first_search do |part|
    if Prism::CallNode === part && part.name == :sum && !part.arguments && !part.block && !part.safe_navigation?
      edges = evidence(reports,row[:path],part)
      if edges && edges.all? { |c,e| c.last == ["::Array#sum"] && e[2] == "::Array[::Integer]" }
        calls << {offset:part.location.start_offset,expr:part.slice,receiver:part.receiver.slice,edges:}
      end
    end
    false
  end
  next if calls.empty?
  row.slice(:key,:path,:file,:sha,:decl,:body).merge(calls:)
end
raise unless ledger.one?
entry = ledger.first
# Limit the checker experiment to the direct price calculation. Do not
# change the general Array#sum contract for any other receiver.
raise unless entry[:calls].map { _1[:expr] }.sort == ["extras.sum","surcharges.values.sum"]
raise unless entry[:decl].include?("*::Integer extras") && entry[:decl].include?("**::Integer surcharges")
raise unless entry[:body].lines.map(&:strip) == [
  "base = rate(zone) + extras.sum + surcharges.values.sum + (insured ? 100 : 0)",
  "adjust ? adjust.call(base) : base"]
rate = rows.select { _1[:key] == [entry[:key].first,:instance,:rate] }
raise unless rate.one? && rate.first[:types].last == "::Integer"
entry[:rate] = rate.first.slice(:sha,:decl,:body)
Dir.mkdir(out)
FileUtils.mkdir("#{out}/appcopy")
%w[Gemfile Gemfile.lock Rakefile Steepfile app bin config db test vendor].each { FileUtils.cp_r("#{app}/#{_1}","#{out}/appcopy/") }
file = "#{out}/appcopy/#{entry[:path]}"
text = File.read(file)
raise if text.include?("integer_sum")
entry[:calls].each do |c|
  raise unless text.scan(c[:expr]).one?
  text.sub!(c[:expr],"integer_sum(#{c[:receiver]})")
end
raise unless text.sub!("  private\n","  private\n  def integer_sum(numbers)\n    total = 0\n    numbers.each { |n| total += n }\n    total\n  end\n")
File.write(file,text)
%w[direct lowered].each do |phase|
  dir = "#{out}/#{phase}"
  FileUtils.cp_r(source,dir)
  path = "#{dir}/sig/#{entry[:file]}"
  sig = File.read(path)
  raise unless sig.sub!(entry[:decl],entry[:decl].gsub("::Numeric","::Integer"))
  if phase == "lowered"
    raise unless sig.sub!("  private def rate:", "  private def integer_sum: (::Array[::Integer]) -> ::Integer\n  private def rate:")
  end
  RBS::Parser.parse_signature(sig)
  File.write(path,sig)
end
File.write("#{out}/fold.json",JSON.pretty_generate({verified:false,ledger:,requires:"all rest and keyword-rest values Integer including external inputs; ordinary arithmetic, standard Array#sum with default 0, no overrides, stable rate, no mutations",
  revoke:"invalidate on any changed source, target or domain; lowered calls are not original checker gains"}))
