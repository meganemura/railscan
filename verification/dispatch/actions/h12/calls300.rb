require "csv"
require "parser/ruby34"
require "rbs"
require "json"
require "prism"
require "digest"
audit=JSON.parse(File.read(ARGV.fetch(0)))
data=JSON.parse(File.read(ARGV.fetch(1)))
raise unless data.fetch("pins").all?{|path,sha|Digest::SHA256.file(path).hexdigest==sha}
rows=[]
audit.select{|f|f["shipped"].empty?}.each do |f|
  owner=Object.const_get(f["owner"])
  cache=owner.instance_method(f["name"])
  path=cache.source_location.first
  tree=Prism.parse_file(path)
  raise unless tree.success?
  walk=lambda do |n,d,closed|
    if Prism::DefNode===n
      d=n
      closed=!d.receiver && owner.method_defined?(d.name) || (!d.receiver && owner.private_method_defined?(d.name))
      closed &&= owner.instance_method(d.name).source_location==[path,d.location.start_line]
    elsif Prism::BlockNode===n || Prism::LambdaNode===n || Prism::ClassNode===n || Prism::ModuleNode===n || Prism::SingletonClassNode===n
      closed=false
    elsif Prism::CallNode===n && n.name.to_s==f["name"] && !n.receiver
      entry={path:,line:n.location.start_line,offset:n.location.start_offset,caller:d&.name,method:f["name"],targets:[]}
      rows<<entry
      if closed && !n.arguments && !n.block
        data["snapshot"].each do |s|
          next unless s["fact"]==f.reject{|k,_|k=="shipped"} && s["fragment"]
          klass=Object.const_get(s["host"])
          next unless klass.instance_method(f["name"]).owner==owner
          caller=klass.instance_method(d.name)
          route=[caller.owner.name]
          unless caller.owner==owner
            parent=caller.super_method
            start=caller.source_location
            override=tree.value.breadth_first_search do |node|
              Prism::DefNode===node && !node.receiver && node.name==d.name && start==[path,node.location.start_line]
            end
            if parent&.owner==owner && override && Prism::StatementsNode===override.body &&
               override.body.body.one? && Prism::SuperNode===override.body.body.first
              route<<owner.name
            else
              (entry[:unresolved]||=[])<<klass.name
              next
            end
          end
          entry[:targets]<<{host:klass.name,route:,type:s["fragment"],requires:s["absent"],deps:f["deps"]}
        end
      end
    end
    n.compact_child_nodes.each{|c|walk.call(c,d,closed)}
  end
  walk.call(tree.value,nil,false)
end
File.write(ARGV.fetch(2),JSON.pretty_generate(rows))
p rows.group_by{|r|r[:method]}.transform_values{|a|[a.count{|r|!r[:targets].empty?},a.size,a.sum{|r|r[:targets].size}]}
tsv=CSV::TSV.new(+"",headers:["key"],write_headers:true)
raise unless tsv.instance_variable_get(:@writer).instance_of?(CSV::Writer)
raise unless rows.any?{|r|r[:targets].any?{|t|t[:route]==["CSV::TSV","CSV"]}}
