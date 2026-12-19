require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb","*.jbuilder")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
templates=JSON.parse(File.read(full+"/facts.json")).fetch("templates")
turbo=[]
inputs=[]
templates.each do |t|
  next unless t["code"]
  tree=Prism.parse(t["code"])
  raise if !tree.success? && t["code"].match?(/turbo_stream|sanitize_search_result/)
  todo=[tree.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n
    site=[t["path"],n.location.start_offset]
    args=n.arguments&.arguments || []
    if n.name==:sanitize_search_result
      raise unless !n.receiver && args.one? && %w[leaf.title_match leaf.content_match].include?(args.first.slice)
      inputs << [*site,args.first.name]
    elsif n.receiver&.slice=="turbo_stream"
      kw=args.last
      next unless Prism::KeywordHashNode===kw
      raise if kw.elements.any?{|e| !e.is_a?(Prism::AssocNode)}
      pairs=kw.elements.to_h{|e| [e.key.slice,e.value]}
      raise unless pairs.size==kw.elements.size
      raise unless kw.elements.all?{|e| Prism::SymbolNode===e.key && e.key.slice.end_with?(":")}
      next unless pairs.key?("partial:")
      partial=pairs.fetch("partial:")
      raise unless partial.is_a?(Prism::StringNode)
      target=templates.fetch(templates.index{|x| x["path"]=="app/views/"+File.dirname(partial.unescaped)+"/_"+File.basename(partial.unescaped)+".html.erb"})
      raise unless pairs.fetch("locals:").slice.match?(/\A\{\s*leaf: @leaf\s*\}\z/)
      turbo << [*site,n.name,target["path"],Array(target["rendered_by"]).include?(t["path"])]
    end
  end
end
raise unless turbo.all?{|e| e[3]=="app/views/leaves/_edit.html.erb"}
raise unless turbo.map{|e| e[2]}.sort==[:append,:replace]
raise unless inputs.map(&:last).tally=={title_match:2,content_match:3}
tests=[]
paths.grep(/\.rb$/).each do |path|
  src=File.read(root+"/"+path)
  next unless src.include?("sanitize_search_result")
  tree=Prism.parse(src)
  raise unless tree.success?
  todo=[tree.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && n.name==:sanitize_search_result
    raise unless n.arguments.arguments.one? && Prism::StringNode===n.arguments.arguments.first
    tests << [path,n.location.start_offset]
  end
end
raise unless tests.size==4
rbs=File.read(base+"/searches_helper.rbs")
blocked=!(hold & %w[fts closure]).empty?
unless blocked
  raise unless rbs.sub!("def sanitize_search_result: (untyped html)", "def sanitize_search_result: (::String? html)")
end
RBS::Parser.parse_signature(rbs)
FileUtils.cp_r(base,out)
File.write(out+"/searches_helper.rbs",rbs)
File.write(out+".json",JSON.pretty_generate({boot:,inputs:,tests:,turbo:,blocked:,verified:false,rename:false,
  requires:["reviewed create->collection->partial entry plus saved JSON show and literal tests","stable view helpers and projection aliases","FTS highlight/snippet via adapter yield text or NULL; empty query yields no rows"],
  invalidate:"recheck source, boot, adapter and render closure; HOLD=fts or closure"}))
p [turbo,inputs.size,tests.size]
