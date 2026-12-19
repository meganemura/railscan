require_relative "../../bridge133"
require "ripper"
require "open3"
require "fileutils"
app,file,input,out=ARGV
raise unless Bridge133.sha(file)=="2880653015ed0c88b5186f3cbbd2d4635f42f6af95c109c123d5f03a9b8db558"
raise unless Bridge133.sha(input)=="7c8e5455e80282257b9f728970c3478cb27e029595a315934339da78a3fbe0a9"
slots=[537,574,579,599,697,698,699,786,803,874,875,902,1109,1142]
proofs=JSON.load_file(input).take(slots.size)
raise unless proofs.map{|w|w["slot"]}==slots
lines=File.readlines(file,chomp:true)
idx=Bridge133.inventory(app).to_h{|r|[r[:slots].last[:index],r[:slots].last[:id]]}
rows=proofs.map do |w|
  id=idx.fetch(w["slot"])
  (owner,side,name),path,sha,(line,start,stop),argc=JSON.parse(id)
  src=File.binread("#{app}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==sha && side=="instance" && argc==0
  vis=src.lines.take(line-1).grep(/^\s*(private|protected|public)\s*$/).last&.strip || "public"
  tree=Ripper.sexp(src.byteslice(start...stop))
  raise unless tree[1].one?
  fn=tree[1].first
  raise unless fn[0]==:def && fn[1][1]==name && fn[2]==[:params,*[nil]*7] &&
    fn[3][0]==:bodystmt && fn[3].drop(2).all?(&:nil?)
  tail=fn[3][1].last
  raise unless [:if,:if_mod,:unless_mod].include?(tail[0]) && !tail[3]
  arm=tail[0]==:if ? tail[2].last : tail[2]
  raise unless arm[0]==:method_add_arg
  tag,recv,op,msg=arm[1]
  raise name unless tag==:call && recv[0]==:vcall && recv[1][1]=="errors" && op[1]=="." && msg[1]=="add"
  tokens=fn.flatten
  raise if tokens.include?(:return)
  hits=[]
  head=nil
  lines.each do |l|
    head=l if l.match?(/\A(class|module) /)
    head=nil if l=="end"
    hits<<[head,l] if head&.split&.at(1)==owner && l.match?(/\A\s*(?:private )?def #{Regexp.escape(name)}:/)
  end
  raise unless hits.size<=1
  h,l=hits.first
  {id:id,witnessId:w["id"],owner:owner,name:name,visibility:vis,neg:tail[0]==:unless_mod,
    early:tokens.count(:return0),header:h.to_s,lineText:l.to_s,proof:w}
end
bad=rows.flat_map.with_index do |r,i|
  [r.merge(witnessId:rows[i-1][:id]),r.merge(neg:!r[:neg]),r.merge(early:r[:early]+1),
   r.merge(header:"class ::Other"),r.merge(lineText:r[:lineText]+"?"),
   r.merge(visibility:r[:visibility]=="public" ? "private" : "public")]
end
Dir.mkdir(out)
File.write("#{out}/bindings.json",JSON.generate(rows))
File.write("#{out}/cases.json",JSON.generate(rows+bad))
File.write("#{out}/ids.json",JSON.generate(idx.values_at(*slots)))
%w[GuardExit GuardBinding].each{|n|FileUtils.cp("#{__dir__}/#{n}.lean",out)}
Dir.chdir(out) do
  abort unless system("lean","-o","GuardExit.olean","GuardExit.lean")
  log,status=Open3.capture2e({"LEAN_PATH"=>Dir.pwd},"lean","GuardBinding.lean")
  raise log unless status.success? && !log.include?("sorryAx")
  groups=JSON.parse(log.lines.last)
  raise groups.inspect unless groups==[true]+[false]*29
  got=JSON.parse(log.lines.grep(/^\[/).first)
  raise got.take(14).inspect unless got==[true]*14+[false]*84
  p got.tally
end
