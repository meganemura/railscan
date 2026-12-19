require "json"
require "digest"
root,input,out,kind,*withdraw=ARGV
pins={}
case kind
when "proxy"
  pins[File.join(root,"collection_proxy.rb")]="79a76a01de674648b240e35cb91119bf2191fda12dea605b5c295564a17dd33e"
  pins[input]="722bcbad2fcf7b979821acc3e9dbea04391dcaeb474017b064ac20edaa70d8e6"
  pins[File.join(root,"query_methods.rb")]="dee0dca68aa89473e762cfe259c92da9a0b187308cdd80b8f29f09ed8e95248e"
  pins[File.join(root,"spawn_methods.rb")]="3639dd5a658ed5790a867a8557e5eb86b8c311bba11420a72680e56ab487e743"
  paths={"distinct"=>["CollectionProxy delegate installed","association.scope is Relation","standard QueryMethods#distinct","spawn returns Relation","distinct! returns self"]}
  result="::ActiveRecord::Relation"
when "units"
  pins[File.join(root,"time.rb")]="e58fa79576e6c7aca20ebda206c1c3c93d859afe14b6563cb73845d725709c4a"
  pins[File.join(root,"duration.rb")]="b0eef0b0eecdf138f72eaa45567bf223a3d6972ce047c66306c810aba5d0b30b"
  pins[input]="c4d2585d9d65d8e68e9217776ce7dcfb60eb862cb24838acb3c3f73eeb980f86"
  result="::ActiveSupport::Duration"
  paths={}
  %w[second minute hour day week fortnight].each do |unit|
    plural=unit+"s"
    factory=unit=="fortnight" ? "weeks" : plural
    body=["original Numeric##{plural} body","standard Duration.#{factory}","standard Duration.new"]
    paths[plural]=body
    paths[unit]=["original alias #{unit}"]+body
  end
else
  raise kind.inspect
end
pins.each{|p,h|raise p unless Digest::SHA256.file(p).hexdigest==h}
raise unless (withdraw-paths.keys).empty?
rbs=File.read(input)
paths=paths.except(*withdraw)
paths.each_key do |name|
  pattern=/^  def #{name}: .* -> untyped$/
  raise unless rbs.scan(pattern).one?
  rbs.sub!(pattern){|s|s.sub(/untyped$/,result)}
end
File.write(out,rbs)
File.write(out+".json",JSON.generate({pins:pins,paths:paths,normal:result,assume:"stable lookup and constants, no overriding paths",verified:false,rename:false}))
