require "json"
require "open3"
require "tempfile"
def reject
  g = JSON.parse(File.read(ARGV.fetch(0)))
  yield g["rows"],g["edges"]
  Tempfile.create do |f|
    f.write(JSON.generate(g))
    f.flush
    log,status = Open3.capture2e("lean","--run","#{__dir__}/FetchFlow.lean",f.path)
    raise log if status.success? || !log.include?("bad flow")
  end
end
reject { |_,e| e.pop }
reject { |_,e| e.first["guarded"]=false }
reject { |r,_| r.find { _1["slot"]==387 }["types"].delete("nil") }
reject { |r,_| r.find { _1["slot"]==437 }["types"].delete("::URI::Generic") }
reject { |r,_| r << r.first }
reject { |r,_| r.delete_if { _1["slot"]==391 || _1["slot"]==392 } }
puts "6 flow mutations rejected"
