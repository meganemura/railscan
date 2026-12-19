require_relative "forward_catalog"
r,links,probe,out = ARGV
templates = JSON.parse(pin("#{r}/wbfacts.json","b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("templates")
sites = JSON.parse(pin("#{r}/targs5/ledger.json","28d1337165939042a9c44ff99961cfd75c22a45304ab6fdd988f08c3be35bc5f")).first
names = JSON.parse(pin("#{links}/links.json","1a6085b0d63781dfa40637742599cd4219155b0bbdc16938edce9beda1f7a8a1")).map { |l| l.fetch("name") }.uniq
def calls(src)
  t = Prism.parse(src)
  raise t.errors.inspect unless t.success?
  nodes = [t.value]
  nodes.each { |n| nodes.concat(n.compact_child_nodes) }
  nodes.grep(Prism::CallNode)
end
def record(n)
  block = n.block
  nodes = [n]
  nodes.each { |x| nodes.concat(x.compact_child_nodes) }
  {name:n.name.to_s,offset:n.location.start_offset,inlineBlock:!block || Prism::BlockNode === block,
   forward:nodes.any? { |x| Prism::ForwardingArgumentsNode === x },
   escapes:nodes.filter_map { |x| x.type.to_s if [:break_node,:return_node,:redo_node,:retry_node].include?(x.type) }}
end
wanted = sites.filter_map { |path,line,m,b,_| [path,line,m,b] if names.include?(m) }
rows = templates.flat_map do |t|
  next [] unless t["code"]
  calls("def render_template\n"+t["code"]+"\nend").filter_map do |n|
    key = [t["path"],n.location.start_line-1,n.name.to_s,!!n.block]
    next unless wanted.include?(key) && !n.receiver
    [key,record(n)]
  end
end
raise unless wanted.size == 19 && rows.map(&:first).sort == wanted.sort
tests,table = JSON.load_file("#{probe}/results.json")
original,refined = %w[prior decoded].map do |mode|
  a,b,_ = table.fetch(mode)
  raise unless a.sort == b.sort
  a.map(&:first)
end
synthetic = tests.drop(1).each_with_index.map do |src,i|
  found = calls(src).select { |n| names.include?(n.name.to_s) }
  raise unless found.one?
  record(found.first).merge(before:original.include?(i+2),after:refined.include?(i+2))
end
p rows.map { |_,s| s.values_at(:inlineBlock,:forward,:escapes) }.tally
File.write(out,JSON.generate({rows:rows.map(&:last),synthetic:,paths:rows.map(&:first)}))
