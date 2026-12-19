require "json"
require "tmpdir"
Dir.mktmpdir do |dir|
  out=File.join(dir,"certificate")
  {""=>"111","db"=>"100","shape"=>"110","env"=>"010","cache"=>"000","order"=>"000","binding"=>"000"}.each do |hold,expected|
    raise unless system({"HOLD"=>hold},Gem.ruby,File.join(__dir__,"wb_pair_certificate.rb"),*ARGV,out)
    rules=JSON.parse(File.read(out)).fetch("rules")
    raise hold unless rules.values_at("raw","second","source").map{|r|r["active"] ? 1 : 0}.join==expected
  end
end
[nil,"raw"].product([nil,{},[],1,Object.new]).each do |env,db|
  pair=[env,db]
  raw,second=pair
  raise unless raw.equal?(env) && second.equal?(db)
end
cached=Object.new
def cached.==(pair)
  pair.reverse!
  false
end
pair=["raw",42]
unless cached==pair
  raw,_=pair
  raise unless raw==42
end
puts "7 masks, 10 ordered pairs, mutation counterexample"
