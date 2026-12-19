# frozen_string_literal: true
require_relative "inventory"
require "open3"
require "rbconfig"

root,out = ARGV
Dir.mkdir(out)
param = "#{out}/param"
lookup = "#{out}/lookup"
def run(file,*args)
  system(RbConfig.ruby,"#{__dir__}/#{file}.rb",*args,exception:true)
end
run("request",root,param)
run("request_lookup",root,param,lookup)
def read(path) = JSON.parse(File.read(path))
evidence = read("#{param}/plans.json")
params = evidence.fetch("plans")
all = evidence.fetch("inventory")
# Check the denominator independently of the owner walker.
sites = []
Dir.glob("app/**/*.rb",base:root).each do |path|
  tree = Prism.parse_file("#{root}/#{path}")
  raise unless tree.success?
  tree.value.breadth_first_search do |node|
    sites << [path,node.location.start_offset] if Prism::DefNode === node
    false
  end
end
raise unless sites.tally == all.map { [_1.fetch("path"),_1.fetch("site")[1]] }.tally
def key(r) = r.fetch_values("key","path","sha","site")
pq = read("#{param}/queries.json").each_slice(params.size).to_a.fetch(3)
pindex = params.zip(pq).to_h { |r,q| [key(r),q] }
lqs = read("#{lookup}/lookup.json")
batches = lqs.each_slice(lqs.size/(1+lqs.first.fetch("available").size)).with_index.map do |queries,i|
  lindex = queries.to_h { |q| [key(q),q] }
  file = "#{lookup}/arm#{i}.rbs"
  signatures = RBS::Parser.parse_signature(File.read(file)).last.to_h do |d|
    raise unless d.members.one?
    m = d.members.first
    witness = queries.find { _1["key"] == [d.name.to_s,m.kind.to_s,m.name.to_s] }
    mod = witness&.fetch("kind",nil) == "module"
    raise unless d.is_a?(mod ? RBS::AST::Declarations::Module : RBS::AST::Declarations::Class)
    raise unless m.visibility == (mod ? nil : :private) && m.overloads.one?
    type = m.overloads.first.method_type
    raise unless type.type.param_to_s.empty? && !type.block
    [[d.name.to_s,m.kind.to_s,m.name.to_s],type.type.return_type.to_s]
  end
  actual = []
  sites = all.flat_map do |r|
    count = r.fetch("params").size
    (0..count).map do |n|
      id = JSON.generate([*key(r),n])
      leaf = n==count
      value = leaf ? signatures.delete(r["key"]) : nil
      actual << [id,value]
      {id:id,param:leaf ? pindex[key(r)] : nil,lookup:leaf ? lindex[key(r)] : nil}
    end
  end
  raise unless signatures.empty?
  {population:sites.map { _1[:id] },sites:sites,actual:actual}
end
first = batches.first
cases = batches.dup
i = first[:actual].index { _1.last == "::ActionController::Parameters" }
j = first[:actual].index { _1.last&.end_with?("?") }
[[i,"::String"],[j,first[:actual][j].last.delete_suffix("?")]].each do |n,t|
  bad = first[:actual].map(&:dup)
  bad[n][-1] = t
  cases << first.merge(actual:bad)
end
cases << first.merge(actual:first[:actual].select(&:last))
cases << first.merge(sites:first[:sites].reverse)
path = "#{out}/certificate.json"
File.write(path,JSON.generate(cases))
log,ok = Open3.capture2("bash","#{__dir__}/joint_lean.sh",path,"requests")
raise log unless ok.success? && JSON.parse(log.lines.last) == [true]*batches.size+[false]*4
File.write("#{out}/audit.log",log)
puts log.lines.last
