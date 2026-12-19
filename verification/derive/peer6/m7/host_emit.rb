require_relative "forward_catalog"
compact,final,local = ARGV
fresh = JSON.parse(pin("#{final}/view.json","0b8b6061f5509d1cb710b4c7e9469bfa8ab8438a97b55927dabe7be6129ba7c7"))
[:local,:shadow].each do |stage|
  dest = "#{local}/#{stage}"
  Dir.mkdir(dest)
  FileUtils.cp_r("#{compact}/sig",dest)
  keys = JSON.load_file("#{dest}.keys")
  rows = fresh.select{|r|keys.include?(r.values_at("iface","method"))}
  raise unless rows.size==keys.size && rows.all?{|r|r["changed"]}
  File.write("#{dest}/view.json",JSON.generate(rows))
  pending = rows.to_h{|r|[r.values_at("iface","method"),r]}
  Dir.glob("#{dest}/sig/**/*.rbs").sort.each do |path|
    bytes = File.read(path)
    edits = []
    RBS::Parser.parse_signature(bytes).last.grep(RBS::AST::Declarations::Interface).each do |d|
      next unless d.name.to_s.end_with?("::_View")
      d.members.each do |m|
        r = pending.delete([d.name.to_s,m.name.to_s])
        next unless r
        raise r.inspect unless branches(m)==[r["original"]]
        loc = m.overloads.first.method_type.location
        edits << [loc.start_pos,loc.end_pos,r["provider"]]
      end
    end
    edits.sort.reverse_each{|i,j,t|bytes[i...j]=t}
    File.write(path,bytes) unless edits.empty?
  end
  raise unless pending.empty?
  abort unless system(RbConfig.ruby,"#{__dir__}/view_audit.rb",compact,dest,"#{dest}/audit")
end
