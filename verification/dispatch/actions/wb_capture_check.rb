require "json"
def capture(&block)
  block.call
end
def wrapper(&block)
  capture(&block)
  "formatted"
end
raise unless wrapper{42}=="formatted" && wrapper{next 42}=="formatted"
raise unless wrapper{break 42}==42
ledger,*paths=ARGV
sites=JSON.parse(File.read(ledger)).fetch("sites")
raise unless paths.size==4
paths.each_slice(2).with_index do |(report,delta),i|
  d=JSON.parse(File.read(delta))
  raise unless %w[missing added errors_added errors_removed held drift].all?{|k|d.fetch(k).empty?}
  expected=sites.map{|f,sha,s,h,e|[f,s,i==0 ? h : e,"link_to"]}
  raise unless d.fetch("gains").tally==expected.tally
  doc=JSON.parse(File.read(report))
  expected.each do |file,s,e,m|
    calls=doc.fetch("files").find{|f|f["path"]==file}.fetch("calls")
    selected=calls.select{|r|r.values_at("start","end","method_name")==[s,e,m]}
    raise unless selected.one? && selected.first.values_at("kind","method_decls","return_type")==["typed",["::ActionView::Helpers::NavigationHelper#link_to"],"::String"]
  end
end
