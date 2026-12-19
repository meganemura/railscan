# frozen_string_literal: true
require_relative "bridge133"
require "open3"
root,prior,out,*cut = ARGV
raise unless Bridge133.sha("#{prior}/actual.json") == "d6c2a9082d66bed8b53834256980b8767e1b783c6144caac34dc36835ab25f05"
raise unless Bridge133.sha("#{prior}/candidate.rbs") == "f4011bdac720542e96759bd510e08cfd446b5fa41b8f2a2334c29c9d37f57895"
a = JSON.parse(File.read("#{prior}/actual.json"))
rows = Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } } == a.map(&:first)
defs = rows.to_h { [_1[:slots].last[:index],_1] }
fragment = +""
files = Dir.glob("app/**/*.{rb,erb}", base:root).sort
digest = Digest::SHA256.hexdigest(files.map { |f| f+"="+Bridge133.sha("#{root}/#{f}") }.join)
raise unless digest == "37915c69ba1953ed56f14069ad752d25545ae28c03f7c531740630764f3cf65b"
safe = "::ActiveSupport::SafeBuffer"
time = "::Time | ::ActiveSupport::TimeWithZone"
laws = {
  "views"=>"pinned ERB output calls, ordinary scalar routes and locals; no additional callers",
  "link"=>"ordinary Rails link_to returns SafeBuffer",
  "options"=>"fresh option hashes and arrays; ordinary class_names, link_to and nested aria writes",
  "partial"=>"nonstreaming link_post HTML partial returns String subtype",
  "time"=>"persisted timestamp or guarded timestamp present, ordinary content_tag",
  "excerpt"=>"nullable markeddown_comment and URL; normal Nokogiri fragment serialization and html_safe",
  "user"=>"present associated user, story/comment/mod mail message content or nil",
  "tag"=>"Tag from association or tag lookup; tag_link called by UsersHelper too"
}
raise unless (cut-laws.keys).empty?
spec = {
  294=>[["#{safe}?","::String?",safe],%w[excerpt]],
  302=>[["::String","::String","{ ?class: ::String, ?aria: { ?current: ::String } }",safe],%w[link options]],
  306=>[["::String","::String","{ ?confirm: ::String, ?class_name: ::String, ?params: { type: ::String, show_story: bool, show_tree_lines: bool | ::String | nil } }","::String"],%w[partial options]],
  323=>[["::Tag","{ ?id: ::String }",safe],%w[link options tag]],
  325=>[[time,safe],%w[time]],
  328=>[["::String",time,safe],%w[time]],
  371=>[["::User","::Story | ::Comment | ::ModMailMessage | nil","{ ?class: ::Array[::String], ?name: ::String?, ?aria: { label: ::String } }",safe],%w[link options user]],
  376=>[["::User","::String"],%w[user]]
}
names = spec.keys.to_h { |i| [defs[i][:key].last,i] }
sites = []
def scan_args(hash,prefix="")
  raise hash.slice unless Prism::HashNode === hash || Prism::KeywordHashNode === hash
  hash.elements.flat_map do |pair|
    raise pair.slice unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
    k = prefix+pair.key.unescaped
    [k]+(Prism::HashNode === pair.value ? scan_args(pair.value,k+".") : [])
  end
end
def needs(record,parent=nil)
  record.all_fields.flat_map do |key,(type,required)|
    k = [parent,key].compact.join(".")
    raise "required root key" if required && !parent
    (required ? [[parent,k]] : []) + (RBS::Types::Record === type ? needs(type,k) : [])
  end
end
def allowed(record,prefix="")
  record.all_fields.flat_map do |key,(type,_)|
    k = prefix+key.to_s
    [k]+(RBS::Types::Record === type ? allowed(type,k+".") : [])
  end
end
files.grep(/\.erb$/).each do |file|
  text = File.read("#{root}/#{file}")
  text.scan(/<%=(.*?)%>/m) do |(code)|
    offset = Regexp.last_match.begin(1)
    next unless names.keys.any? { code.strip.start_with?(_1) }
    ast = Prism.parse(code)
    n = ast.value.statements.body.first
    raise code unless ast.success? && ast.value.statements.body.one? && Prism::CallNode === n && !n.receiver
    i = names.fetch(n.name.to_s)
    r = defs[i]
    args = n.arguments.arguments
    last = RBS::Parser.parse_type(spec.fetch(i).first[-2])
    is_options = RBS::Types::Record === last
    sites << {slot:i,path:file,offset:offset,code:code,supplied:args.size,total:r[:params].size,
      required:r[:signature].count { _1.first=="req" },
      keys:is_options && args.size==r[:params].size ? scan_args(args.last) : [],
      needs:is_options ? needs(last) : [],
      allowed:is_options ? allowed(last) : []}
  end
end
raise unless sites.map { _1[:slot] }.tally == {294=>1,302=>28,306=>8,323=>7,325=>23,328=>1,371=>24,376=>3}
Dir.mkdir(out)
file = "#{out}/views.json"
File.write(file,JSON.generate(sites))
rule = "#{__dir__}/ViewArgs.lean"
log,ok = Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
plans = spec.map do |i,(types,local)|
  deps = local+["views"]
  r = defs.fetch(i)
  owner,_,name = r[:key]
  raise unless r[:slots].size == types.size
  if (deps & cut).empty?
    args = r[:signature].zip(types).map do |(kind,_),ty|
      raise unless %w[req opt].include?(kind)
      kind == "opt" ? "?(#{ty})" : ty
    end
    fragment << "module #{owner}\n  def #{name}: (#{args.join(", ")}) -> (#{types.last})\nend\n"
    r[:slots].zip(types).each do |s,t|
      raise if a[s[:index]].last
      a[s[:index]][1] = t
    end
  end
  {slot:i,types:types,deps:deps,body:r[:body]}
end
stats = rows.map do |r|
  n = r[:slots].count { a[_1[:index]].last }
  n.zero? ? :none : n == r[:slots].size ? :full : :partial
end.tally
stats.merge!(derived:a.count(&:last),total:a.size,verified:[])
text = File.read("#{prior}/candidate.rbs")+fragment
RBS::Parser.parse_signature(text)
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/helpers.json",JSON.pretty_generate({plans:plans,laws:laws,digest:digest,cut:cut,rule:Bridge133.sha(rule),stats:stats,log:log}))
p stats
