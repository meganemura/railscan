require "json"
require "prism"
require "digest"

root,slots,*reports=ARGV
raise unless reports.size==2
types=File.readlines(slots,chomp:true).map { |r| r.split("\t") }.group_by { |r| r.take(3) }
rows=reports.map do |report|
  JSON.parse(File.read(report)).fetch("files").flat_map do |file|
    gaps=file.fetch("diagnostics").select { |d| d["code"].include?("Undeclared") }
    next [] if gaps.empty?
    path=file.fetch("path")
    tree=Prism.parse_file(root+"/"+path)
    raise unless tree.success?
    gaps.map do |g|
      line,col=g.fetch("start").values_at("line","column")
      hits=[]
      tree.value.statements.body.grep(Prism::ModuleNode).each do |mod|
        next unless Prism::StatementsNode===mod.body
        mod.body.body.grep(Prism::CallNode).each do |call|
          next unless call.name==:class_methods && !call.receiver && Prism::BlockNode===call.block
          call.block.body.body.grep(Prism::DefNode).each do |n|
            next unless !n.receiver && n.name_loc.start_line==line && n.name_loc.start_column==col
            key=["::"+mod.constant_path.slice.delete_prefix("::")+"::ClassMethods","false",n.name.to_s]
            hits<<[key,types.fetch(key,[]).map { |r| r.last(2) }]
          end
        end
      end
      raise if hits.size>1
      [path,line,col,g["code"],hits.first]
    end
  end.sort_by { |r| r.take(4) }
end
shared=rows.first & rows.last
matched=shared.filter_map(&:last)
ts=matched.flat_map(&:last)
puts JSON.pretty_generate(slots:Digest::SHA256.file(slots).hexdigest,reports:reports.map { |f| Digest::SHA256.file(f).hexdigest },
  counts:rows.map(&:size),shared:shared.size,concern:matched.size,declared:ts.count { |_,t| t!="untyped" },
  denominator:ts.size,matched:matched,locations:shared.map { |r| r.take(4) },verified:false)
