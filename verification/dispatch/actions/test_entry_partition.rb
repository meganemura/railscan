require "json"
require "date"
rows=JSON.parse(File.read(ARGV.fetch(0))).fetch("rows")
db=[Date.today]
samples=[[{},1,{}],{},nil,false,true,1,"x"].map{|v|JSON.generate(v)}+[nil,"{"]
raise unless rows.size==samples.size
rows.zip(samples).each do |row,raw|
  selection=begin
    if raw
      v=JSON.parse(raw)
      Array===v ? v : [v]
    end
  rescue JSON::ParserError
    nil
  end
  selected=selection || db
  raise unless selected.equal?(db)==row["build"].nil?
  next if selected.equal?(db)
  limit=row.fetch("constructor_upper")
  raise unless selected.grep(Hash).size==(limit.is_a?(Integer) ? limit : 2)
end
raise unless Array({"x"=>1}).grep(Hash).empty?
puts "9 arrivals and direct hash passed"
