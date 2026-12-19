require_relative "forward_catalog"
compact,base,final,out = ARGV
old = JSON.parse(pin("#{base}/view.json","c4a243539deb6167f7436058fbc6a94ac1339faec3e51dbe4fc824ca0ec84fd3"))
fresh = JSON.parse(pin("#{final}/view.json","0b8b6061f5509d1cb710b4c7e9469bfa8ab8438a97b55927dabe7be6129ba7c7"))
index = ->(r){r.values_at("iface","method")}
raise unless old.map(&index)==fresh.map(&index)
kinds = {"turbo_refreshes_with"=>1,"turbo_refresh_method_tag"=>1,"turbo_refresh_scroll_tag"=>1,
         "content_for"=>2,"turbo_frame_tag"=>4}
changes = old.zip(fresh).reject{|a,b|a==b}
raise unless changes.size==75 && changes.all?{|a,b|kinds.key?(a["method"]) &&
  a.except("provider","requires")==b.except("provider","requires") && a["provider"]!=b["provider"]}
Dir.mkdir(out)
File.write("#{out}/changes.json",JSON.generate(changes.map{|a,b|[index.call(a),kinds.fetch(a["method"]),a["provider"],b["provider"]]}))
8.times do |mask|
  dest = "#{out}/#{mask}"
  Dir.mkdir(dest)
  FileUtils.cp_r("#{final}/sig",dest)
  rows = old.zip(fresh).map{|a,b|mask.anybits?(kinds.fetch(a["method"],0)) ? b : a}
  File.write("#{dest}/view.json",JSON.generate(rows))
  pending = rows.zip(fresh).reject{|a,b|a==b}.to_h{|a,b|[index.call(a),[a,b]]}
  Dir.glob("#{dest}/sig/**/*.rbs").sort.each do |path|
    bytes = File.read(path)
    edits = []
    RBS::Parser.parse_signature(bytes).last.grep(RBS::AST::Declarations::Interface).each do |d|
      next unless d.name.to_s.end_with?("::_View")
      d.members.each do |m|
        a,b = pending.delete([d.name.to_s,m.name.to_s])
        next unless a
        raise unless branches(m)==[b["provider"]]
        loc = m.overloads.first.method_type.location
        edits << [loc.start_pos,loc.end_pos,a["provider"]]
      end
    end
    edits.sort.reverse_each{|i,j,t|bytes[i...j]=t}
    File.write(path,bytes) unless edits.empty?
  end
  raise unless pending.empty?
  abort unless system(RbConfig.ruby,"#{__dir__}/view_audit.rb",compact,dest,"#{dest}/audit")
end
