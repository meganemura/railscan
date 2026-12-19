require "json"
root=ARGV.fetch(0)
j=JSON.load_file("#{root}/findings.json")
scarp=4.times.map do |i|
  dir="#{root}/v#{i}"
  raw=IO.popen(%w[scarp check --jobs=1 --format=json],chdir:dir,&:read)
  raise unless [0,1].include?($?.exitstatus)
  files=JSON.parse(raw).fetch("files")
  f=files.select{|x|x["path"]=="case.rb"}
  raise unless f.one? && f.first["status"]=="typed" && f.first["unchecked"]==[]
  raise unless (files-f).all?{|x|x.fetch("diagnostics",[]).empty?}
  actual=f.first.fetch("diagnostics").map do |x|
    n=x.fetch("start").fetch("line")-5
    raise unless (0...126).cover?(n)
    [*n.divmod(14),x.fetch("severity")]
  end
  ref=j["logs"].fetch(i)
  raise unless actual.sort==ref.sort
  p [i,actual.size,(actual-ref).take(3),(ref-actual).take(3)]
  actual
end
File.write("#{root}/scarp_read.json",JSON.generate(j.merge("logs"=>scarp)))
