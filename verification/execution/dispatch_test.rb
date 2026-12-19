require_relative "dispatch"
require_relative "lower"
require "tmpdir"

Dir.mktmpdir do |root|
  path = "app/models/box.rb"
  FileUtils.mkdir_p(File.join(root,"app/models"))
  src = "class Box\n def go; 'é'; record; end\nend\n"
  File.binwrite(File.join(root,path),src)
  sha = Digest::SHA256.hexdigest(src)
  d = Prism.parse(src).value.statements.body.first.body.body.first
  lower = Lower.new(sha)
  lower.expr(d.body)
  site = lower.sites.fetch(0)
  row = {"file"=>path,"sha"=>sha,"start"=>d.location.start_offset,"stop"=>d.location.end_offset,"sites"=>[site]}
  edge = {"site"=>[path,sha,{"line"=>2,"column"=>15},{"line"=>2,"column"=>21},"record"],
          "hold"=>[],"candidates"=>["Box#record"],"complete"=>false,
          "dependencies"=>["source:#{path}","selector:record","body:Box#record"]}
  get = ->(edges,events) { Dispatch.new(root,edges,events).resolve(row,site) }
  raise unless get.call([edge],[]) == {key: site,target: "Box#record",dependencies: edge["dependencies"],complete: false}
  [nil,["reload"],["body:Box#record"],["selector:record"],["unknown"]].each do |events|
    raise if get.call([edge],events)
  end
  [[],[edge,edge],[edge.merge("candidates"=>["a","b"])],[edge.merge("hold"=>["open"])],
   [edge.merge("candidates"=>[nil])]].each { |rows| raise if get.call(rows,[]) }
  raise unless get.call([edge],["selector:other"])
end
puts "12 dispatch controls passed"
