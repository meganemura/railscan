require_relative "forward_catalog"
app,lib,out=ARGV
src=pin("#{app}/test/fixtures/oauth/clients.yml","69b50d80065c43a51c0bca6b5c08a66151aba9a87dc6cc381863809426012296")
# Pinned inline JSON lists only. Never evaluate template code.
lists=src.scan(/^(\w+):\n((?:  [^\n]+\n?)+)/).to_h do |name,block|
  ar=JSON.parse(block.match(/^  redirect_uris: (\[.*\])$/).captures.first)
  raise unless ar.all?(String)
  [name,ar]
end
def label(call)
  return unless Prism::CallNode===call && call.name==:oauth_clients && !call.receiver
  arg=call.arguments.arguments
  arg.first.unescaped if arg.one? && Prism::SymbolNode===arg.first
end
sites=[]
Dir.glob("#{app}/test/**/*.rb").sort.each do |path|
  parsed=Prism.parse_file(path)
  raise path unless parsed.success?
  parents={}
  xs=[parsed.value]
  xs.each{|x|x.compact_child_nodes.each{|n|parents[n]=x;xs<<n}}
  xs.grep(Prism::CallNode).each do |x|
    next unless x.name==:first && Prism::CallNode===x.receiver && x.receiver.name==:redirect_uris
    raise if x.arguments || x.block || x.receiver.arguments
    r=x.receiver.receiver
    row={path:path.delete_prefix(app+"/"),sha:Digest::SHA256.file(path).hexdigest,line:x.location.start_line,expr:x.slice}
    sites<<row
    origin=case r
    when Prism::CallNode then r
    when Prism::InstanceVariableReadNode
      writes=xs.grep(Prism::InstanceVariableWriteNode).select{|v|v.name==r.name}
      if writes.one? && parents[parents[parents[writes.first]]]&.slice&.start_with?("setup do")
        row[:setup]=true
        writes.first.value
      end
    when Prism::LocalVariableReadNode
      cursor=x
      found=nil
      while (parent=parents[cursor])
        if Prism::StatementsNode===parent
          parent.body.take_while{|v|v!=cursor}.reverse_each do |v|
            if Prism::LocalVariableWriteNode===v && v.name==r.name
              found=v.value
            elsif Prism::MultiWriteNode===v && v.lefts.first.name==r.name && Prism::ArrayNode===v.value
              found=v.value.elements.first
            end
            break if found
          end
        end
        break if found || Prism::DefNode===parent
        cursor=parent
      end
      found
    end
    row[:label]=label(origin)
    row[:origin]=origin&.location&.start_line
  end
end
raise unless sites.size==17
Dir.mkdir(out)
rows=sites.map{|x|{entries:lists.fetch(x[:label],[]),bound:!!x[:label],stable:true,standard:true}}
# Conditional replay. Bound includes successful setup and unchanged local binding.
all=rows.flat_map{|r|[r,r.merge(bound:false),r.merge(stable:false),r.merge(standard:false),r.merge(entries:[])]}
File.write("#{out}/rows.json",JSON.generate(all))
log,ok=Open3.capture2e({"LEAN_PATH"=>File.absolute_path(lib)},"lean","#{__dir__}/FixtureHead.lean",chdir:out)
raise log unless ok.success? && !log.include?("sorryAx")
proof=JSON.parse(log.lines.last)
raise unless proof.size==all.size
proof.each_slice(5).with_index do |(accepted,*neg),i|
  raise if neg.any?
  sites[i][:conditional]=accepted
end
File.write("#{out}/sites.json",JSON.generate(sites))
p sites.group_by{|s|s[:label]}.transform_values(&:size)
