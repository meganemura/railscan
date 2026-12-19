require_relative "bridge133"
require "open3"
require "rbs"
root,ledger,path,out=ARGV
raise unless Bridge133.sha(ledger)=="05769bf5cf810a38b226e14db3a5be490ed8f3c99f1a69f5c4ce630a3abf4863"
a=JSON.parse(File.read(ledger))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
members={}
RBS::Parser.parse_signature(File.read(path)).last.each do |d|
  d.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
    members[[d.name.to_s,m.kind.to_s,m.name.to_s]]=m
  end
end
lookup=lambda do |owner,side,name|
  m=members.fetch([owner,side,name])
  raise unless m.overloads.one?
  m.overloads.first.method_type.type.return_type.to_s
end
leaves={
 554=>[lookup.call("::User","instance","ids_replied_to")],
 567=>["::Integer"],
 602=>lookup.call("::IntervalHelper","singleton","interval_start").split(" | "),
 825=>["nil"],847=>["0"],
 851=>[lookup.call("::ShortId::CandidateId","instance","generate_id")],
 976=>["::String","nil"],
 786=>["::ActiveModel::Error","nil"]
}
entries=rows.flat_map do |r|
  r[:slots].filter_map do |slot|
    i=slot[:index]
    next if a[i].last
    m=members[r[:key]]
    node=r[:node]
    tail=node.body.body.last
    if r[:key].last=="initialize"
      raise unless slot==r[:slots].last && m.visibility==:private && lookup.call(*r[:key])=="void"
      raise unless [:instance_variable_write_node,:call_node,:if_node].include?(tail.type)
      mode="init"
      projection="privateVoid"
      ts=leaves.fetch(i)
    else
      raise if m
      projection="absent"
      if i==786
        raise unless File.read("#{root}/#{r[:path]}").match?(/protected\s+def one_foreign_key_present/) &&
          tail.slice.start_with?("errors.add(")
        mode="guarded"
        ts=leaves.fetch(i)
      else
        raise unless [399,426,443].include?(i) && r[:signature]==[["rest","args"]]
        walk=lambda do |n|
          raise if (Prism::LocalVariableReadNode===n && n.name==:args) ||
            %i[forwarding_super_node forwarding_arguments_node].include?(n.type)
          n.compact_child_nodes.each { walk.call(_1) }
        end
        walk.call(node.body)
        mode="unused"
        ts=[]
      end
    end
    {slot:i,key:r[:key],source:r[:sha],tail:tail.slice,mode:mode,projection:projection,leaves:ts,bound:ts.uniq,credited:false}
  end
end
raise unless entries.size==11
bad=entries.map { _1.merge(credited:true) }+entries.map { _1.merge(bound:_1[:bound].empty? ? ["top"] : []) }+
  entries.map { _1.merge(projection:"public") }
File.write(out,JSON.pretty_generate(entries))
File.write(out+".cases",JSON.generate(entries+bad))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/Residual.lean",out+".cases")
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*entries.size+[false]*bad.size
p [entries.map { _1[:mode] }.tally,bad.size]

# Generate only closed terms over a fixed vocabulary. The Prism translation,
# normal completion of prefixes and the external summaries remain premises.
env={
  "size"=>[a.fetch(566).last],
  "reply"=>[lookup.call("::User","instance","ids_replied_to")],
  "period"=>lookup.call("::IntervalHelper","singleton","interval_start").split(" | "),
  "generate"=>[lookup.call("::ShortId::CandidateId","instance","generate_id")],
  "short"=>["::String","nil"],"input"=>[a.fetch(975).last],
  "add"=>["::ActiveModel::Error"]
}
raise unless env["input"]==["::Story"]
terms={"size"=>"size","@user.ids_replied_to(comment_ids)"=>"reply",
  "IntervalHelper.interval_start(length)"=>"period","generate_id"=>"generate",
  "short_id_or_story.short_id"=>"short","short_id_or_story"=>"input",
  'errors.add(:base, "moderation should be linked to only one object")'=>"add"}
emit=lambda do |n|
  case n.type
  when :nil_node then ".nilLit"
  when :integer_node
    raise unless n.value==0
    ".zero"
  when :hash_node
    raise unless n.elements.empty?
    ".emptyHash"
  when :instance_variable_write_node then "(.write #{emit.call(n.value)})"
  when :if_node
    yes=emit.call(n.statements.body.last)
    no=n.subsequent ? emit.call(n.subsequent.statements.body.last) : ".nilLit"
    op=n.predicate.slice=="short_id_or_story.is_a?(Story)" ? '.knownTrue "story"' : ".branch"
    "(#{op} #{yes} #{no})"
  when :call_node
    if n.attribute_write?
      raise unless n.arguments.arguments.one?
      "(.write #{emit.call(n.arguments.arguments.first)})"
    else
      "(.external #{terms.fetch(n.slice).inspect})"
    end
  when :local_variable_read_node then "(.external #{terms.fetch(n.slice).inspect})"
  else raise n.type.inspect
  end
end
code=File.read("#{__dir__}/TailExit.lean")+"\nopen TailExit\ndef facts : Env where\n  guards k := k == \"story\"\n  types\n"
env.each { |k,ts| code<<"    | #{k.inspect} => #{ts.inspect}\n" }
code<<"    | _ => []\n"
entries.reject { _1[:mode]=="unused" }.each do |e|
  node=rows.fetch(rows.index { _1[:key]==e[:key] })[:node]
  term=emit.call(node.body.body.last)
  code << <<~LEAN
    theorem exit#{e[:slot]} (w : World)
        (calls : ∀ k t, w.call k t → t ∈ facts.types k)
        (guards : ∀ k, w.test k false → facts.guards k = false)
        (t : String) (run : Run w #{term} t) : t ∈ (#{e[:bound].inspect} : List String) :=
      certify facts #{term} _ (by decide) w calls guards t run
  LEAN
  if e[:slot]==976
    code<<"example : \"::Story\" ∈ infer { facts with guards := fun _ => false } #{term} := by decide\n"
  end
end
File.write(out+".lean",code)
system("lean",out+".lean",exception:true)
