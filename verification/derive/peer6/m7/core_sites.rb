require "prism"
require "digest"
require "json"
root,out=ARGV
files=Dir.glob("#{root}/app/**/*.rb").sort
raise "empty app" if files.empty?
hashes={}
rows=[]
files.each do |file|
  src=File.binread(file)
  path=file.delete_prefix("#{root}/")
  hashes[path]=Digest::SHA256.hexdigest(src)
  parsed=Prism.parse(src)
  raise file unless parsed.success?
  todo=[parsed.value]
  todo.each do |node|
    todo.concat(node.compact_child_nodes)
    next unless Prism::CallNode===node
    name=node.name
    if name==:new && node.receiver&.slice=="Time"
      name=:Time_new
    end
    next unless %i[first last sample loop times require Time_new].include?(name)
    args=node.arguments&.arguments || []
    shape=args.empty? ? :empty : args.any?{|a|Prism::SplatNode===a} ? :splat : :supplied
    rows<<[path,node.location.start_offset,name,shape,node.block&.type]
  end
end
p [files.size,rows.size,rows.map{|r|r[2,2]}.tally]
File.write(out,JSON.generate([hashes,rows]))
