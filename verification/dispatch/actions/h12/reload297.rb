require "json"
require "rbconfig"
require "tmpdir"
require "digest"
Dir.mktmpdir do |dir|
  runs=["","-rparser/runner"].map.with_index do |flag,i|
    paths=%w[memo hosts epoch].map{|s|"#{dir}/#{s}#{i}.json"}
    system(RbConfig.ruby,*([flag]-[""]),File.join(__dir__,"epoch296.rb"),*paths,out:File::NULL,exception:true)
    JSON.parse(File.read(paths.last))
  end
  before,after=runs
  raise unless before["pins"]==after["pins"]
  path=before["changes"].keys.find{|f|f.end_with?("/parser/runner.rb")}
  revoke=before["changes"].fetch(path)
  raise unless revoke==[["CSV","parser"],["CSV::TSV","parser"]]
  raise if after["changes"].key?(path)
  key=->(r){[r["host"],r["fact"]["name"]]}
  raise unless before["snapshot"].map(&key).sort==after["snapshot"].map(&key).sort
  restored=after["snapshot"].select{|r|revoke.include?(key.call(r))}
  raise unless restored.size==2 && restored.all? do |r|
    sites=r["writes"].select{|w|w[1]==path}
    r["fragment"] && sites.size==2 && sites.all?{|m,_,_,s|m=="Parser::Runner" && s=="disjoint"}
  end
  p revoked:revoke.size,restored:restored.size,independent:before["snapshot"].size-revoke.size
end
