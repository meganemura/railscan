require "json"
# Supply pairs of span deltas and corresponding call reports in order:
# nullable, two witnesses, only the second witness.
raise unless ARGV.size==6
ARGV.each_slice(2).zip([16,18,17]).each do |(delta,report),count|
  d=JSON.parse(File.read(delta))
  raise unless %w[missing added held drift errors_removed].all?{|k|d.fetch(k).empty?}
  raise unless d.fetch("errors_added").size==18-count && d.fetch("gains").size==count
  files=JSON.parse(File.read(report)).fetch("files").to_h{|f|[f["path"],f]}
  d.fetch("errors_added").each do |(path,diag),n|
    raise unless n==1 && diag.fetch("header").include?("checksum")
    raise if count==17 && path!="app/models/book.rb"
  end
  d.fetch("gains").each do |path,a,b,name|
    calls=files.fetch(path).fetch("calls").select{|r|r.values_at("start","end","method_name")==[a,b,name]}
    raise unless calls.one? && calls.first["kind"]=="typed"
    type=calls.first.fetch("return_type")
    raise if type.include?("untyped")
    next unless name=="checksum"
    raise unless type=="(::String | nil)"
    raise if count==17 && path!="app/models/picture.rb"
  end
end
puts "validated all gained spans and local withdrawal"
