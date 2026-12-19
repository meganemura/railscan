require_relative "forward_exit"
root,saved,source,dest=ARGV
raise if File.exist?(dest)
ledger=JSON.parse(File.read(source))
raise unless ledger["boot"]==Digest::SHA256.file("#{saved}/full/facts.json").hexdigest
facts=JSON.parse(File.read("#{saved}/full/facts.json"))
trees={}
read=lambda do |path|
  trees[path] ||= begin
    src=File.binread("#{root}/#{path}")
    raise unless facts.dig("inputs","files",path)==Digest::SHA256.hexdigest(src)
    Prism.parse(src).value
  end
end
rows=[]
ledger["result"].first["proof"]["calls"].each do |record|
  owner=record["owner"]
  c=facts["controllers"].find { _1["name"]==owner }
  resolve=lambda do |name|
    site=c["defined"].fetch(name)
    nodes=all(read.call(site["path"]),Prism::DefNode).select { _1.name.to_s==name && _1.location.start_line==site["line"] }
    raise unless nodes.one?
    nodes.first
  end
  record["origins"].each do |origin|
    entry=origin["entry"]
    fn=resolve.call(entry)
    all(fn,Prism::CallNode).each do |send|
      next unless send.name==:perform_later && Prism::ConstantReadNode===send.receiver && send.arguments&.slice==record["value"]
      next unless Prism::InstanceVariableReadNode===send.arguments.arguments.first
      callbacks=c["callbacks"].select { |cb| cb["method"] && (!cb["only"] || cb["only"].include?(entry)) && !cb["except"].include?(entry) && !cb["conditional"] }
      deps=origin["paths"].map do |write|
        sites=(callbacks.map { _1["method"] }.select { c["defined"].key?(_1) }+[entry]).filter_map do |name|
          defn=resolve.call(name)
          matches=all(defn,Prism::InstanceVariableWriteNode).select { _1.location.start_line==write["line"] && _1.slice==write["assignment"] }
          next unless matches.one?
          next if name==entry && matches.first.location.end_offset>=send.location.start_offset
          {method:name,path:c.dig("defined",name,"path"),byte:matches.first.location.start_offset,source:write["source"]}
        end
        raise unless sites.one?
        sites.first
      end
      job=send.receiver.slice
      file="app/jobs/"+job.gsub(/([a-z])([A-Z])/,'\1_\2').downcase+".rb"
      perform=all(read.call(file),Prism::DefNode).select { _1.name==:perform }
      raise unless perform.one? && perform.first.parameters.requireds.one?
      conditions=all(fn,Prism::IfNode).select { _1.location.start_offset<send.location.start_offset && _1.location.end_offset>send.location.end_offset }
      raise unless conditions.all? { _1.statements.location.start_offset<=send.location.start_offset && _1.statements.location.end_offset>=send.location.end_offset }
      rows<<{owner:,entry:,path:record["path"],line:send.location.start_line,byte:send.message_loc.start_offset,
        job:,file:,arg:perform.first.parameters.requireds.first.location.start_offset,guards:conditions.map { _1.predicate.slice },deps:}
    end
  end
end
raise unless rows.size==2 && rows.map { _1[:job] }.uniq.one? && rows.flat_map { _1[:deps] }.map { _1[:source] }.uniq.one?
variants=[nil,*rows.flat_map { _1[:deps].map { |x| x[:method] } }.uniq].map do |removed|
  sites=rows.map { |r| r.merge(type:r[:deps].any? { _1[:method]==removed } ? nil : r[:deps].first[:source]) }
  {removed:,sites:,joined:sites.all? { _1[:type] } ? sites.first[:type] : nil}
end
p variants.map { [_1[:removed],_1[:sites].map { |s| [s[:line],s[:type]] },_1[:joined]] }
File.write(dest,JSON.pretty_generate({variants:,verified:false,boot:ledger["boot"],input:Digest::SHA256.file(source).hexdigest,
  sources:facts["inputs"]["files"].slice(*trees.keys),assumptions:ledger["assumptions"]+[
    "only registered entries; guards hold at send, successful instance dispatch rules out nil",
    "helpers and save callbacks do not rebind the ivar, no alternate job entry or payload mutation",
    "joined applies only to these sends, not a proof of complete perform inputs"]}))
