require "digest"
require "json"
root,lock,out=ARGV
def pinned(path,hash)
  raise path unless Digest::SHA256.file(path).hexdigest==hash
  File.read(path)
end
data=pinned(lock,"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c")
versions=%w[minitest nokogiri].to_h do |n|
  v=data.lines.filter_map{|l|l[/^    #{n} \(([0-9.]+)\)$/,1]}
  raise unless v.one?
  gem n,v.first
  require n
  [n,v.first]
end
sources={
  "si.rb"=>"e07725c554aa96b54cd5a1f2a2a1532fbdabeeafacf2d720a260cb4d88860036",
  "safe_buffer.rb"=>"599f1a179c3dd2bd6b60fd7b0c598b1f61d842c3a5e9e0713dc63636d4632a27"
}
entries=sources.map do |file,sha|
  body=pinned("#{root}/#{file}",sha)
  raise unless body.match?(/^module ActiveSupport\b/)
  matches=body.scan(/^  class (\w+) < String$/)
  raise unless matches.one?
  ["ActiveSupport::"+matches.first.first,"String",file,sha]
end
[Minitest::Runnable,Minitest::Test,Nokogiri::XML::Attr].each do |c|
  file=Object.const_source_location(c.name).first
  spec=Gem.loaded_specs.fetch(c.name.split("::").first.downcase)
  raise unless file.start_with?(spec.full_gem_path+"/")
  entries << [c.name,c.superclass.name,file.delete_prefix(spec.full_gem_path+"/"),Digest::SHA256.file(file).hexdigest]
end
Dir.mkdir(out)
Dir.mkdir("#{out}/api")
File.write("#{out}/names.json",JSON.generate({versions:,entries:}))
File.open("#{out}/api/external.rbs","w") do |f|
  f.puts "module ::Minitest","end"
  entries.each{|name,parent,*|f.puts "class ::#{name} < ::#{parent}","end"}
end
