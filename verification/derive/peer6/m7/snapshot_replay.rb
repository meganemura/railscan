require_relative "view_snapshot"
require "open3"

def snapshot_replay(out,controllers,hosts,pairs,queries,providers,source,inventory)
  names = hosts.each_with_index.to_h do |h,i|
    name = "FixtureHost#{i}Controller"
    Object.const_set(name,controllers.fetch(h))
    [h,name]
  end
  facts = JSON.load_file(source)
  facts.fetch("views").each{|v|v["owner"]="::"+names.fetch(v["owner"],"NoFixtureController")}
  raw = JSON.generate(facts)
  proof = ViewSnapshot.capture(raw)
  raise unless proof.fetch(:rows).size==1148
  origins = JSON.load_file(inventory)
  fields = %i[owner name original digest line]
  expected = providers.map{|p|fields.zip(origins.fetch(p)).to_h}
  File.write("#{out}/snapshot.json",JSON.generate(proof))
  raise unless controllers.all?{|h,c|names.fetch(h)==c.name}
  emit = lambda do |data|
    raise ArgumentError unless data[:facts]==Digest::SHA256.hexdigest(raw) &&
      data[:format]==facts.fetch("sigfactory") && data[:rows].map{|r|r.take(3)}==ViewSnapshot.candidates(facts)
    by = data[:rows].to_h{|r|[r.take(3),r.drop(3)]}
    pairs.map do |h,p|
      owner,name = p.delete_prefix("::").split("#")
      status,original,sha,line = by.fetch([names.fetch(h),owner,name])
      ok = status=="match"
      row = {host:hosts.index(h),publicLookup:ok,effective:ok ? 1 : nil}
      origin = ok ? fields.zip([owner,name,original,sha,line]).to_h : nil
      {entry:{methodId:providers.index(p),row:row},source:origin}
    end
  end
  [proof.merge(facts:"stale"),proof.merge(rows:proof[:rows].drop(1)),
   proof.merge(rows:proof[:rows]+[proof[:rows].first])].each do |bad|
    begin
      emit.call(bad)
      raise "accepted an invalid snapshot"
    rescue ArgumentError
    end
  end
  pool = emit.call(proof)
  file = "#{out}/snapshot.origin"
  File.write(file,JSON.generate([expected,[pool,queries]]))
  raise unless File.binread(file)==File.binread("#{out}/checked.origin")
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/OriginPool.lean",file)
  raise log unless ok.success?
  results = JSON.parse(log.lines.last)
  p [:snapshot,results.count(true),pool.count{|e|e[:source]}]
  raise unless results==[true]*483
end
