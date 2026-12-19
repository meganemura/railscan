require "tmpdir"
require "json"
Dir.mktmpdir do |dir|
  out=File.join(dir,"e")
  {""=>"1111","writer"=>"1100","db"=>"1010","nested_effect"=>"1010","reader"=>"1100",
   "array_equality"=>"1100","no_outer_alias"=>"1100","nil_equality"=>"0011","ordered"=>"0000"}.each do |held,mask|
    raise unless system({"HOLD"=>held},Gem.ruby,File.join(__dir__,"wb_cache_edges.rb"),ARGV.fetch(0),out)
    paths=JSON.parse(File.read(out)).fetch("paths")
    raise if %w[hit unknown].any?{|k|paths[k]["raw"] || paths[k]["second"]}
    raise held unless %w[cold replace].flat_map{|k|paths[k].values_at("raw","second")}.map{|x|x ? 1 : 0}.join==mask
  end
end
raise unless nil.method(:==).owner==BasicObject && [].method(:==).owner==Array
Record=Struct.new(:source,:value)
def step(cache,pair)
  return [:hit,cache] if cache&.source==pair
  raw,second=pair
  [cache ? :replace : :cold,Record.new(pair,[raw,second]).freeze]
end
cases=[nil,"a","b"].product([nil,0,[],{"x"=>[1]}])
counts=Hash.new(0)
cases.each do |prior|
  kind,cache=step(nil,prior)
  counts[kind]+=1
  cases.each do |pair|
    kind,got=step(cache,pair)
    counts[kind]+=1
    raise unless (kind==:hit)==(pair==prior) && got.value==pair
  end
end
# Nested equality receives the fresh second component, even with a frozen cache.
bad=Object.new
def bad.==(arg)
  arg << Object.new
  false
end
_,cache=step(nil,["a",bad])
pair=["a",[]]
kind,result=step(cache,pair)
raise unless kind==:replace && result.value.first=="a" && result.value.last.first.instance_of?(Object)
# A frozen Struct is not a deep freeze. A leaked old source can cause a false hit.
_,cache=step(nil,["a",0])
cache.source[0]="b"
kind,result=step(cache,["b",0])
raise unless kind==:hit && result.value.first=="a"
p counts
