require "json"
require "open3"
require "prism"
require "rbs"
require "fileutils"
out=ARGV.fetch(0)
FileUtils.mkdir_p(out)
# Fixed synthetic source grammar. No caller-supplied Ruby execution.
def lower(nodes,rest)
  nodes.reverse_each do |n|
    case n
    when Prism::IfNode
      raise unless Prism::ElseNode===n.subsequent
      test=Prism::ParenthesesNode===n.predicate ? n.predicate.body.body : [n.predicate]
      raise unless Prism::LocalVariableReadNode===test.last && test.last.name==:flag
      rest={branch:{yes:lower(n.statements.body,rest),no:lower(n.subsequent.statements.body,rest)}}
      rest=lower(test[0...-1],rest)
    when Prism::InstanceVariableWriteNode
      key=n.name.to_s
      raise unless %w[@saved @other].include?(key)
      atom={integer_node:"number",nil_node:"absent",false_node:"falseValue"}.fetch(n.value.type)
      raise if atom=="number" && n.value.slice!="1"
      rest={step:{op:{store:{key:key,a:atom}},rest:rest}}
    when Prism::CallNode
      rest=case n.slice
           when "change(input)" then {step:{op:"opaque",rest:rest}}
           when "raise" then "abort"
           else raise
           end
    else raise
    end
  end
  rest
end
store=->(k,a) { {store:{key:k,a:a}} }
cases={"@saved=1"=>[store.call("@saved","number")],
       "@saved=nil"=>[store.call("@saved","absent")],
       "@saved=false"=>[store.call("@saved","falseValue")],
       "@other=1"=>[store.call("@other","number")],
       "change(input)"=>["opaque"],
       "change(input); @saved=1"=>["opaque",store.call("@saved","number")],
       "raise"=>nil}
rows=[]
defs=[]
guards={"flag"=>[],"(change(input); flag)"=>["opaque"],
        "(@saved=nil; flag)"=>[store.call("@saved","absent")]}
guards.keys.product(cases.keys,cases.keys).each_with_index do |(guard,l,r),i|
  src="def probe#{i}(flag,input); @saved=[1].each { break \"s\" }; if #{guard}; #{l}; else; #{r}; end; @saved; end"
  defs << src
  tree=Prism.parse(src)
  raise unless tree.success?
  init,cond,read=tree.value.statements.body.first.body.body
  raise unless init.slice=='@saved=[1].each { break "s" }' && read.slice=='@saved'
  rows << {code:lower([cond],"readBack"),claims:[cases.fetch(l),cases.fetch(r)].compact.map { |ops| guards.fetch(guard)+ops }}
end
bad=rows.flat_map do |r|
  r[:claims].each_index.map { |i| r.merge(claims:r[:claims].reject.with_index { |_,j| i==j }) }
end
missing=bad.size
rows.each do |r|
  next if r[:claims].empty?
  if r[:code].is_a?(Hash) && r[:code].key?(:step)
    bad << r.merge(claims:r[:claims].map { |ops| ops.drop(1) })
  end
end
path="#{out}/paths.json"
File.write(path,JSON.generate(rows+bad))
log,status=Open3.capture2e("lean","--run","#{__dir__}/BreakPaths.lean",path)
raise log unless status.success?
answers=JSON.parse(log.lines.last)
raise unless answers.size==rows.size+bad.size && answers.drop(rows.size).all?(&:nil?)
host=Class.new { def change(x); @saved=x; end }
source=defs.join("\n")
File.write("#{out}/probe.rb",source)
host.class_eval(source)
sig={}
rows.each_index do |i|
  result=[true,false].product([1,"s",nil,false]).filter_map do |f,x|
    begin
      v=host.new.public_send("probe#{i}",f,x)
      case v
      when Integer then "::Integer"
      when String then "::String"
      when nil then "nil"
      when false then "false"
      else raise TypeError
      end
    rescue RuntimeError
      next
    end
  end.uniq
  if (types=answers[i])
    raise unless types.sort==result.sort
    sig["probe#{i}"]=types.join(" | ")
  else
    raise unless result.empty? || result.size==4
  end
end
rbs="class Probe\n"+sig.map { |k,v| "  def #{k}: (bool, ::Integer | ::String | nil | false) -> (#{v})\n" }.join+"end\n"
File.write("#{out}/probe.rbs",rbs)
members=RBS::Parser.parse_signature(File.read("#{out}/probe.rbs")).last.fetch(0).members
raise unless members.to_h { |m| [m.name.to_s,m.overloads.first.method_type.type.return_type.to_s] }==sig
p [rows.size,sig.size,answers.take(rows.size).each_slice(49).map { |a| a.compact.size },missing,bad.size-missing]
