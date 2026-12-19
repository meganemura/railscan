# Additional comparison for the two-host hypothesis. Keep strict audit unchanged.
require "json"
a,b=ARGV.map do |path|
  JSON.parse(File.read(path))["files"].flat_map do |file|
    Array(file["diagnostics"]).map{|d|[file["path"],d]}
  end
end
changes=[]
expected=a.map do |path,d|
  copy=Marshal.load(Marshal.dump(d))
  if path=="app/helpers/application_helper.rb" && d["code"]=="Ruby::NoMethod"
    pos=d.dig("start","line")
    target={105=>["link_to",0],208=>["content_tag",1]}[pos]
    if target && d.dig("call","method_name")==target.first
      name,i=target
      arg=copy.fetch("call").fetch("arguments").fetch(i)
      raise unless arg=={"node"=>"send","type"=>"untyped"}
      arg["type"]="::String"
      changes<<[pos,name,i]
    end
  end
  [path,copy]
end
raise unless expected.tally==b.tally && changes.size==2
p changes
