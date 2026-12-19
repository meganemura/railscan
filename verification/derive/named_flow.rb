# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "e51420604d097f663e9e66aa386c4f145de44994fbb9f100440caa1abb669c6d"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "a3787a5f76ef553306c8cb4ddeedd6f2a102c4c0413e00b9f2b5e55293bd4767"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
laws = {
  "viewer"=>"view @user is User or nil, records have associated User, no alternate callers",
  "span"=>"guard exits nil or Rails tag.span returns SafeBuffer",
  "story"=>"user or editor User and heredoc String at Story call sites",
  "create"=>"single ModMail.create! returns ModMail, local preserved across association write",
  "batch"=>"AR 8.1.4.1 unloaded Relation find_each with ordinary block returns nil on normal completion",
  "job"=>"scheduled job Boolean from_scratch or default false",
  "images"=>"Rails image_path/image_url return String",
  "sizes"=>"avatar_img integer size, scaling by 2 or literal 100, default 100",
  "dispatch"=>"pinned app, stable dispatch and closed inputs, no nonlocal exit overriding tail"
}
raise unless (cut-laws.keys).empty?
plans = []
add = lambda do |i,args,ret,deps,tail=nil|
  r = defs.fetch(i)
  owner,side,name = r[:key]
  last = r[:node].body.body.last
  if tail
    child = plans.find { _1[:slot] == tail }
    raise unless last.slice == "#{defs.fetch(tail)[:key].first.delete_prefix('::')}.#{defs.fetch(tail)[:key].last}"
    deps += child[:deps]
    ret = child[:types].last
  end
  deps = (deps+["dispatch"]).uniq
  raise unless args.size == r[:signature].size
  args_rbs = r[:signature].zip(args).map do |(mode,key),ty|
    case mode
    when "keyreq" then "#{key}: #{ty}"
    when "key" then "?#{key}: #{ty}"
    when "opt" then "?#{ty}"
    else raise mode
    end
  end
  types = args+[ret]
  sites = files.flat_map do |path|
    File.readlines("#{root}/#{path}").each_with_index.filter_map do |line,k|
      [path,k+1,line.strip] if line.include?(name)
    end
  end
  plans << {slot:i,types:types,deps:deps,tail:tail,source:r[:body],sites:sites}
  next unless (cut & deps).empty?
  kind = owner == "::UsersHelper" ? "module" : "class"
  fragment << "#{kind} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{args_rbs.join(", ")}) -> (#{ret})\nend\n"
  r[:slots].zip(types).each do |s,t|
    raise if a[s[:index]].last
    a[s[:index]][1] = t
  end
end
add.call(374,["::User?","::User"],"::ActiveSupport::SafeBuffer?",%w[viewer span])
add.call(731,["::User","::String"],"::ModMail",%w[story create])
raise unless defs[781][:node].body.body.last.name == :find_each
add.call(781,[],"nil",%w[batch])
add.call(634,[],nil,[],781)
add.call(645,[],nil,[],634)
raise unless defs[398][:params] == ["from_scratch: false"]
add.call(398,["bool"],nil,%w[job],645)
[1045,1047].each do |i|
  raise unless defs[i][:params] == ["size = 100"]
  add.call(i,["::Integer"],"::String",%w[images sizes])
end
Dir.mkdir(out)
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/calls.json",JSON.pretty_generate({plans:plans,laws:laws,digest:digest,cut:cut,stats:stats}))
p stats
