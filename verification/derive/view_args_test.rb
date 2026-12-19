require "tempfile"
require "json"
require "open3"
def reject(path,rule,reason)
  data = JSON.parse(File.read(path))
  yield data
  Tempfile.create do |f|
    f.write(JSON.generate(data))
    f.flush
    log,status = Open3.capture2e("lean","--run","#{__dir__}/#{rule}.lean",f.path)
    raise log if status.success? || !log.include?(reason)
  end
end
def invalid(&block)
  reject(ARGV.fetch(0),"ViewArgs","invalid view call",&block)
end
invalid { |a| a.find { _1["required"]>0 }["supplied"]=0 }
invalid { |a| a.first["keys"] << "unexpected" }
invalid { |a| k=a.find { !_1["keys"].empty? }["keys"]; k << k.first }
invalid do |a|
  row=a.find { |r| r["needs"].any? { |p,c| r["keys"].include?(p) && r["keys"].include?(c) } }
  row["keys"].delete(row["needs"].find { |p,c| row["keys"].include?(p) && row["keys"].include?(c) }.last)
end
reject(ARGV.fetch(1),"AccessFlow","visibility mismatch") do |a|
  a.find { _1["actual"]=="private" }["actual"]="public"
end
puts "rejected 5 mutations"
