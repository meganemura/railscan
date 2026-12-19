require_relative "mint_replay"
require "open3"
require "fileutils"
app,gemfile,prior,out=ARGV
pins={"#{app}/lib/markdown_renderer.rb"=>"d184acf52ca069889ad8fa1ec674d470bb03ef7b60941a653cfd6ebbd4998bbe",
      "#{app}/Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
      gemfile=>"8ad1889c0355ff4c47174af14edd06d62f45a326da1da6e8a121d59bdcd2e9e9",
      "#{prior}/decoded.json"=>"24bc4fb89fb8d4668715c440a046adb8f83dc950f942f9f938e1e7ff2c25d2a1",
      "#{prior}/certificate.json"=>"668ab41207e94b6bcff18cf09866084bd46dc4cbe5e245bf98b8a14b15ac96f2"}
data=pins.map{|f,h|pin(f,h)}
rows=JSON.parse(data[-2])
expected,decoded=JSON.parse(data.last)
raise unless expected==decoded
log,ok=Open3.capture2e("lean",File.join(__dir__,"Callback.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
types=JSON.parse(log.lines.first)
keys=%w[header.header_level header.return header.text image.alt_text image.title image.url unique_id.return unique_id.text]
raise unless types.size==keys.size && !types.include?("REJECT")
Dir.mkdir(out)
path="markdown_renderer.rbs"
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,values:keys.zip(types).to_h,
  assumptions:["closed native callback sites only; rc_render.c buf2str, INT2FIX",
   "unique_id called only by header; standard then, parameterize and interpolation",
   "fresh Hash.new(0), only integer increments, stable dispatch, no nonlocal block exit",
   "manual mapping to Callback.helper/header, image return inherited"],
  withdrawal:"any change invalidates whole overlay; rebuild from prior"}))
FileUtils.cp_r("#{prior}/sig",out)
text=File.read("#{prior}/sig/#{path}")
[437,438,439,440,442,443,446,447].each_with_index do |line,j|
  row=rows.fetch(line-2)
  owner,kind,name,slot=row["key"]
  raise unless row.values_at("line","path","decoded")==[line,path,"untyped"] &&
    [owner,kind,"#{name}.#{slot}"]==["::MarkdownRenderer","false",keys[j]]
  e=expected.fetch(rows.map{|r|r["key"].take(3)}.uniq.index(row["key"].take(3)))
  raise unless JSON.parse(e["key"])==[path,owner,kind,name] && e["branches"].one?
  old=e["branches"].first
  ty=old.sub(slot=="return" ? /untyped$/ : /untyped(?= #{slot}\b)/,types[j])
  raise unless old!=ty && text.sub!("def #{name}: #{old}","def #{name}: #{ty}")
  e["branches"]=[ty]
  row.merge!("decoded"=>types[j],"type"=>types[j],"status"=>"fill")
end
File.write("#{out}/sig/#{path}",text)
decl=RBS::Parser.parse_signature(File.read("#{out}/sig/#{path}")).last.fetch(0)
raise unless decl.name.to_s=="::MarkdownRenderer"
decoded.each do |row|
  file,owner,kind,name=JSON.parse(row.fetch("key"))
  next unless file==path
  raise unless owner==decl.name.to_s
  members=decl.members.grep(RBS::AST::Members::MethodDefinition).select{|m|m.name.to_s==name && m.kind==(kind=="true" ? :singleton : :instance)}
  raise unless members.one?
  m=members.first
  row.merge!("visibility"=>m.visibility.to_s,"branches"=>m.overloads.map{|b|b.method_type.to_s})
end
raise unless expected==decoded
File.write("#{out}/certificate.json",JSON.generate([expected,decoded]))
File.write("#{out}/decoded.json",JSON.pretty_generate(rows))
p rows.group_by{|r|r["key"].take(3)}.values.map{|g|g.count{|r|r["type"].include?("untyped")}.then{|n|n==0 ? :full : n==g.size ? :missing : :partial}}.tally
