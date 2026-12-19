require "json"
require "prism"
root,full,slots,report,out=ARGV
rows=File.readlines(slots,chomp:true).map{|l|l.split("\t")}
raise unless rows.size==943
open=rows.select{|r|r.last=="untyped"}
targets=open.reject{|r|r[3]=="result"}.map{|o,k,m,*|o+(k=="true" ? "." : "#")+m}.uniq
files=JSON.parse(File.read(report)).fetch("files").group_by{|f|f["path"]}
paths=JSON.parse(File.read(full+"/facts.json")).dig("inputs","files").select{|p,_|p.end_with?(".rb") && p!="config/sigfactory.rb"}
require "digest"
calls=[]
uncertain=[]
arrays=0
paths.each do |p,sha|
  src=File.join(root,p)
  raise p unless Digest::SHA256.file(src).hexdigest==sha
  tree=Prism.parse_file(src)
  raise p unless tree.success?
  by_span=files.fetch(p,[]).flat_map{|f|f.fetch("calls",[])}.group_by{|c|[*c["start"].values_at("line","column"),*c["end"].values_at("line","column"),c["method_name"]]}
  writes=Hash.new{|h,k|h[k]=[]}
  queue=[]
  tree.value.breadth_first_search do |n|
    arrays+=1 if Prism::ArrayNode===n
    writes[n.name]<<n.location.start_offset if Prism::LocalVariableWriteNode===n && Prism::ArrayNode===n.value
    queue<<n if Prism::CallNode===n && n.arguments
    false
  end
  queue.each do |n|
    l=n.location
    kinds=n.arguments.arguments.filter_map do |a|
      if Prism::ArrayNode===a
        "literal"
      elsif Prism::LocalVariableReadNode===a && writes[a.name].any?{|pos|pos<a.location.start_offset}
        "possible_local"
      end
    end
    next if kinds.empty?
    key=[l.start_line,l.start_column,l.end_line,l.end_column,n.name.to_s]
    group=by_span.fetch(key,[])
    owners=group.flat_map{|c|Array(c["method_decls"])}.uniq
    row=[p,key,kinds,owners,owners & targets]
    calls<<row
    uncertain<<row unless group.one? && owners.one?
  end
end
summary={paths:paths.size,arrays:arrays,open:open.size,open_inputs:open.count{|r|r[3]!="result"},
    candidate_calls:calls.size,uncertain:uncertain.size,overlap:calls.count{|r|!r.last.empty?}}
File.write(out,JSON.generate({summary:summary,calls:calls,warning:"candidate screen; local names may shadow, aliases omitted, unmatched spans and dynamic dispatch remain open"}))
p summary
p calls.flat_map(&:last).tally
