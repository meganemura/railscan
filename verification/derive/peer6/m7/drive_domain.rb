require_relative "forward_catalog"
base,api,out = ARGV
rows = JSON.parse(pin("#{base}/view.json","c4a243539deb6167f7436058fbc6a94ac1339faec3e51dbe4fc824ca0ec84fd3"))
sha = "0191e828653c5ca50b33b04b466a136d336482fcc05529ed8aea4e91f0e937dc"
src = pin("#{api}/turbo-rails-2.0.11/app/helpers/turbo/drive_helper.rb",sha)
names = %w[method scroll]
guards = names.map do |k|
  fallback = src.match(/def turbo_refresh_#{k}_tag\(#{k} = :(\w+)\)/)[1]
  allowed = src.match(/raise ArgumentError, [^\n]+ unless #{k}\.in\?\(%i\[ ([a-z ]+) \]\)/)[1].split
  raise unless src.include?("provide :head, turbo_refresh_#{k}_tag(#{k})")
  {fallback:,allowed:}
end
raise unless src.include?("def turbo_refreshes_with("+names.zip(guards).map{|k,g|"#{k}: :#{g[:fallback]}"}.join(", ")+")")
Dir.mkdir(out)
file = "#{out}/guards.json"
File.write(file,JSON.generate(guards+[guards.first.merge(fallback:"reset")]))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/DriveDomain.lean",file)
raise log unless ok.success?
method,scroll,bad = JSON.parse(log.lines.last)
raise unless bad=="" && method!="" && scroll!=""
updates = {
  "turbo_refresh_method_tag"=>["?untyped method","?#{method} method"],
  "turbo_refresh_scroll_tag"=>["?untyped scroll","?#{scroll} scroll"],
  "turbo_refreshes_with"=>["?method: untyped, ?scroll: untyped","?method: #{method}, ?scroll: #{scroll}"]
}
pending = rows.select{|r|updates.key?(r["method"])}.to_h{|r|[r.values_at("iface","method"),r]}
raise unless pending.size==45
FileUtils.cp_r("#{base}/sig",out)
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  bytes = File.read(path)
  edits = []
  RBS::Parser.parse_signature(bytes).last.grep(RBS::AST::Declarations::Interface).each do |d|
    d.members.each do |m|
      r = pending.delete([d.name.to_s,m.name.to_s])
      next unless r
      raise unless r["sha"]==sha && r["active"].any? && r["active"].all? && branches(m)==[r["provider"]]
      target = r["provider"].sub(*updates.fetch(r["method"]))
      raise if target==r["provider"]
      r["provider"] = RBS::Parser.parse_method_type(target).to_s
      r["requires"] = [r["requires"],"standard in?, Symbol membership, normal tag/provide dispatch, guards.json"]
      loc = m.overloads.first.method_type.location
      edits << [loc.start_pos,loc.end_pos,target]
    end
  end
  edits.sort.reverse_each{|a,z,t|bytes[a...z]=t}
  File.write(path,bytes) unless edits.empty?
end
raise unless pending.empty?
File.write("#{out}/view.json",JSON.generate(rows))
