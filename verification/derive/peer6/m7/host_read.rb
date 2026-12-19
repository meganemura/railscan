require_relative "forward_catalog"
base,signed,steps,out = ARGV
source = JSON.parse(pin(steps,"8b0780a8fa8b97d6b3cb0b090d0a89f7fa1b92f07b847799200b3440965594a7"))
expected = source["result"].select{|r|r["group"]=="one_visible"}
catalog = JSON.parse(pin("#{signed}/all.json","89d4655dc4caade4f2800ab1e253f4f06648c9d5c07064deaf7822c0cc31adb1")).last
original = {}
Dir.glob("#{base}/sig/**/*.rbs").sort.each do |file|
  RBS::Parser.parse_signature(File.read(file)).last.grep(RBS::AST::Declarations::Interface).each do |d|
    next unless d.name.to_s.end_with?("::_View")
    d.members.each do |m|
      key = [d.name.to_s,m.name.to_s]
      raise if original.key?(key)
      original[key] = branches(m)
    end
  end
end
raise unless original.size==1501 && catalog.size==1501
reads = %w[local shadow].map{|stage|JSON.load_file("#{out}/#{stage}/audit/all.json").last}
%w[local shadow].each_with_index do |stage,index|
  pool,queries = JSON.load_file("#{out}/#{stage}.json")
  raise unless queries.size==483
  by = expected.map{|r|r["key"]}.zip(queries).to_h
  rows = catalog.map do |e|
    iface,name,owner = JSON.parse(e["key"])
    raise unless owner==iface && e["visibility"]=="public"
    key = [iface,name]
    {baseline:e.merge("branches"=>original.fetch(key)),candidate:e,query:by.delete(key)}
  end
  raise unless by.empty?
  file = "#{out}/#{stage}.replay"
  File.write(file,JSON.generate([pool,[rows,[reads[index],reads[1-index],reads[index].drop(1)]]]))
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/HostRead.lean",file)
  raise log[0,400] unless ok.success? && JSON.parse(log.lines.last)==[true,false,false]
  puts log
end
