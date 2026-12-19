require "json"
def document?(x)
  case x
  when String,Integer,Float,true,false,nil then true
  when Array then x.all? { document?(_1) }
  when Hash then x.all? { |k,v| String===k && document?(v) }
  else false
  end
end
samples=[nil,false,true,1,0.5,"s",[],{},{"x"=>[nil,1]},[{"x"=>false}]]
samples.product(samples).each do |raw,db|
  parsed=JSON.parse(JSON.generate(raw))
  stored=JSON.parse(JSON.generate(db))
  [parsed.is_a?(Array) ? parsed : [parsed],stored].each do |entries|
    raise unless document?(entries)
    Array(entries).each do |entry|
      raise unless document?(entry)
      raise if Hash===entry && !document?(entry["x"])
    end
  end
end
raise unless Array({"x"=>1})==[["x",1]]
dirty=[{}]
dirty.first["x"]=Object.new
raise if document?(dirty)
base,full,none,*partial=ARGV
read=->(path){File.readlines(path+"/embed_provider.rbs")}
raise unless read[none]==read[base]
raise unless [full,*partial].map { |dir| (read[dir]-read[base]).size }==[4,1,2,3]
