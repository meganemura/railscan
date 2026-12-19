require_relative "forward_catalog"
base,out,provider=ARGV
rows=JSON.parse(pin("#{base}/view.json","ab7f5ea21c7bf63a10c475d33d25d0844328c56847198f6fc68d988739a06da0"))
# Remove one view's context evidence, keeping it in every denominator.
missing="::Accounts::CustomStylesController"
rows.each do |r|
  r["parents"].each_with_index{|owner,i|r.fetch("active")[i]=false if owner==missing && (!provider || provider==r["key"])}
end
Dir.mkdir(out)
FileUtils.cp_r("#{base}/sig",out)
cert=rows.map do |r|
  r.slice("provider","original","active").merge("unique"=>r.fetch("unique",true),"shape"=>r.fetch("shape",true))
end
file="#{out}/availability.json"
File.write(file,JSON.generate(cert))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewProjection.lean",file)
raise log unless ok.success? && !log.include?("sorryAx")
read=JSON.parse(log.lines.last)
raise unless rows.size==read.size
by=rows.zip(read).to_h{|r,s|[r.values_at("iface","method"),[r,s]]}
seen=[]
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  bytes=File.read(path)
  edits=[]
  RBS::Parser.parse_signature(bytes).last.grep(RBS::AST::Declarations::Interface).each do |d|
    next unless d.name.to_s.end_with?("::_View")
    d.members.each do |m|
      key=[d.name.to_s,m.name.to_s]
      next unless by.key?(key)
      seen<<key
      r,s=by.fetch(key)
      raise unless branches(m)==[r["provider"]] && r["changed"]
      r["changed"]=s!=r["original"]
      raise if r["changed"]==(r["parents"].include?(missing) && (!provider || provider==r["key"]))
      loc=m.overloads.first.method_type.location
      edits<<[loc.start_pos,loc.end_pos,s] unless r["changed"]
    end
  end
  edits.sort.reverse_each{|a,z,t|bytes[a...z]=t}
  File.write(path,bytes) unless edits.empty?
end
raise unless seen.sort==by.keys.sort
File.write("#{out}/view.json",JSON.generate(rows))
p rows.count{|x|x["changed"]}
