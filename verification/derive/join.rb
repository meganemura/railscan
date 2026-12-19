# frozen_string_literal: true
require_relative "inventory"
require "tmpdir"
require "fileutils"

manifest,root,ours,one,four,out = ARGV
raise unless Digest::SHA256.file(manifest).hexdigest == "5ea0b053ea3f64c9194c092d331d715e12dbc619a3b3292358b82c89f2fb8389"
grid = File.readlines(manifest).map { JSON.parse(_1) }
def canonical(row)
  owner,kind,name = row[:key]
  [owner.delete_prefix("::"),kind == :singleton,name.to_s]
end
sites = Inventory.sources(root).map do |r|
  n = r.fetch(:node)
  loc = n.name_loc
  args = (n.parameters&.compact_child_nodes || []).map do |p|
    [p.type.to_s,p.name.to_s,p.location.start_line,p.location.start_offset,p.location.end_offset]
  end
  [r[:path],r[:sha],canonical(r),[loc.start_line,loc.start_offset,loc.end_offset],args]
end
raise (sites-grid).inspect unless sites == grid
ids = grid.to_h do |file,sha,key,pos,args|
  [key,[nil,*args.map { _1[3] }].map { |offset| [file,sha,pos[1],offset] }]
end
raise unless ids.size == 81 && ids.values.flatten(1).uniq.length == 136
labels = ids.flat_map { |k,slots| slots.map.with_index { |s,i| [s,[*k,i]] } }.to_h
mine = lambda do |shop,sig|
  rows = Inventory.measure(shop,sig)
  rows.flat_map do |r|
    seq = ids.fetch(canonical(r))
    raise unless seq.first.take(2) == r.values_at(:path,:sha)
    types = r.fetch(:types).rotate(-1)
    raise unless types.size == seq.size
    seq.zip(types)
  end.to_h.select { |_,t| Inventory.concrete?(t) }
end
peer = lambda do |file|
  rows = JSON.parse(File.read(file)).fetch("rows")
  raise unless rows.size == 81 && rows.map { _1.fetch("key") }.uniq.size == 81
  rows.flat_map do |r|
    seq = ids.fetch(r.fetch("key"))
    raise unless seq.first.take(2) == r.fetch_values("file","sha") && seq.size == r.fetch("slots").size
    seq.zip(r.fetch("slots"))
  end.to_h.compact
end
a0,a1 = %w[base after].map { peer.call("#{one}/#{_1}.json") }
b0 = mine.call(root,"#{root}/sig/sigfactory")
b1 = mine.call(root,ours)
c0 = mine.call(four,"#{four}/sig/sigfactory")
dir = ARGV[6] || File.readlines("#{four}/changes.log").first.strip
c1 = Dir.mktmpdir do |tmp|
  FileUtils.cp_r("#{four}/sig/sigfactory/.",tmp)
  Dir.glob("#{dir}/**/*.rbs").each do |p|
    dest = "#{tmp}/#{p.delete_prefix(dir+"/")}"
    raise dest unless File.file?(dest)
    FileUtils.cp(p,dest)
  end
  mine.call(four,tmp)
end
sets = [a0,a1,b0,b1,c0,c1]
added = sets.each_slice(2).map { |a,b| b.keys-a.keys }
common = sets.each_slice(2).map { |a,_| a.keys }.reduce(:|)
union = sets.map(&:keys).reduce(:|)
names = ->(seq) { seq.map { labels.fetch(_1) } }
p baseline:[a0.size,b0.size,c0.size],base_only_three:names.call(b0.keys-a0.keys),base_only_one:names.call(a0.keys-b0.keys)
p end_sizes:[a1.size,b1.size,c1.size],net:added.map(&:size),pairwise:added.combination(2).map { |a,b| (a&b).size },
  all_three:added.reduce(:&).size,additional_to_three:names.call(union-b1.keys)
p base_union:common.size,union:union.size,new:union.size-common.size, full:ids.values.count { (_1-union).empty? }
table = labels.map { |pos,k| {position:pos,key:k,values:sets.map { _1[pos] }} }
File.write(out,JSON.pretty_generate(table))
