require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="d2fd0e0cbe48bc33ec9b5b11e5ad9b6393d4971331ec4912ca62efe7560e3c00"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="a36d4a9d99a6c99e643beb3c7491aa0f338bc031ed12c030f0aa151814e6f0f7"
raise unless Bridge133.sha("#{root}/app/models/search_parser.rb")=="41776fcfc7dc278a3aa6498b2a02c78c45afebc5b7ca8f46edf84f95af1f0b2e"
rows=Bridge133.inventory(root)
a=JSON.parse(File.read("#{prior}/actual.json"))
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
calls=rows.filter_map { |r| r[:body].to_s.lines.grep(/Search\.new\(/).map(&:strip) }.flatten
raise calls.inspect unless calls==["@search = Search.new(search_params, @user)","@search = Search.new({results_count: 0}, nil)"]
init=defs.fetch(825)[:node].body.body
rules=%w[what order].map do |name|
  n=init.find { _1.respond_to?(:name) && _1.name.to_s=="@#{name}" }.value
  pred=n.predicate
  raise unless pred.name==:include? && pred.arguments.slice=="params[:#{name}]" &&
    n.statements.slice=="params[:#{name}].to_sym"
  {allowed:pred.receiver.elements.map(&:unescaped),fallback:n.subsequent.statements.body.first.unescaped}
end
Dir.mkdir(out)
file="#{out}/choices.json"
File.write(file,JSON.generate(rules))
rule="#{__dir__}/SearchChoice.lean"
log,ok=Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
what,order=JSON.parse(log.lines.last).map { |xs| xs.map { |x| ":#{x}" }.join(" | ") }
slice="::String | ::Parslet::Slice"
word="{ term: #{slice} } | { shortword: #{slice} }"
tree="#{word} | { quoted: ::Array[#{word}] }"
params="::ActionController::Parameters | { results_count: ::Integer }"
result="{ q: ::String | nil, what: #{what}, order: #{order}, page: ::Integer }"
laws={
  "permit"=>"standard Rails permit and ordinary scalar q string or nil; other caller has only results_count",
  "stable"=>"no mutation of params during initialization or later writes to q/what/order/page; standard symbols and to_i",
  "title"=>"Parslet title production term, shortword or quoted; literal lookup, ordinary string quoting",
  "tokens"=>"ordinary Parslet tokens or joined String; String#gsub and strip",
  "dispatch"=>"pinned method bodies and compatible callers only"
}
raise unless (cut-laws.keys).empty?
text=File.read("#{prior}/candidate.rbs")
plans=[]
{825=>[[params,"::User | nil",nil],%w[permit]],830=>[[result],%w[permit stable]],
 834=>[[tree,"::String"],%w[title]],836=>[[tree,"bool"],%w[title]],
 838=>[[slice,"::String"],%w[tokens]]}.each do |id,(types,deps)|
  r=defs.fetch(id)
  owner,side,name=r[:key]
  raise unless owner=="::Search" && side=="instance" && r[:signature].map(&:first)==["req"]*(types.size-1)
  deps << "dispatch"
  plans << {id:id,body:r[:body],deps:deps,types:types}
  next unless (deps&cut).empty?
  r[:slots].zip(types).each do |slot,t|
    i=slot[:index]
    raise if a[i].last
    a[i][1]=t
  end
  text << "class #{owner}\n  #{id==825 ? "private " : ""}def #{name}: (#{types[0...-1].join(", ")}) -> (#{types.last || "void"})\nend\n"
end
Dir.mkdir("#{out}/evidence")
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/evidence/search.json",JSON.pretty_generate({calls:calls,rule:Bridge133.sha(rule),log:log,laws:laws,plans:plans,cut:cut,verified:[]}))
p a.count(&:last)
