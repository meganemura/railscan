require "json"
ledger,*reports=ARGV
edges=JSON.parse(File.read(ledger)).fetch("edges").fetch("auto_submit_form_with")
raise unless edges.one? && edges.first["pairs"]==[["method","symbol_node"]] && edges.first["absent"].include?("data")
def run(**options)
  removed=options.delete(:data)
  h=removed || {}
  value=h[:controller]
  h[:controller]="action #{value}".strip
  [removed,value,h[:controller]]
end
raise unless run(method: :put)==[nil,nil,"action"]
raise unless run(method: :put,data:{controller:"extra"}).last=="action extra"
raise unless reports.size==2
reports.each do |report|
  f=JSON.parse(File.read(report)).fetch("files").select{|r|r["path"]=="app/helpers/forms_helper.rb"}
  raise unless f.one? && f.first["status"]=="typed" && f.first["diagnostics"].empty?
  calls=f.first.fetch("calls")
  {"delete"=>"nil","[]"=>"nil","[]="=>"::String","strip"=>"::String"}.each do |name,type|
    rows=calls.select{|c|c["method_name"]==name}
    raise name unless rows.one? && rows.first["kind"]=="typed" && rows.first["return_type"]==type
  end
end
