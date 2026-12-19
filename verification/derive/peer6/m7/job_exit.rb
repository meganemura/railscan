require_relative "../../bridge133"
require "rbs"
root,out=ARGV
rows=Bridge133.inventory(root)
raise unless rows.size==769 && rows.sum{|r|r[:slots].size}==1143
jobs=rows.select{|r|[399,426,443].include?(r[:slots].first[:index])}
raise unless jobs.size==3
extra="#{root}/extras/mastodon.rb"
raise unless Bridge133.sha(extra)=="a5f8d5ad4b6499e12279678b91d47d5f9891975ce1dcf4ea8a260aa8df46d421"
m=Prism.parse_file(extra).value.statements.body.first
raise unless m.constant_path.slice=="Mastodon"
add=m.body.body.grep(Prism::DefNode).select{|x|x.name==:add_list_accounts && x.receiver&.slice=="self"}
raise unless add.one?
checkpoint=rows.find{|r|r[:key]==["::WalCheckpointJob","instance","checkpoint"]}
def prefix(tail) = {prefixEffect:{tail:}}
def forward(key,inner) = {forward:{key:,inner:}}
def fork(left,right) = {branch:{left:,right:}}
def lower(body,env)
  xs=body.body
  tail=xs.last
  term=case tail
  when Prism::IfNode
    raise if tail.subsequent
    prefix(fork("bare",lower(tail.statements,env)))
  when Prism::CallNode
    case tail.name
    when :raise
      raise if tail.receiver
      "fail"
    when :system
      raise unless tail.receiver.nil? && tail.slice=="system(<<~SH, exception: true)"
      "system"
    when :execute
      raise unless tail.slice=='connection.execute("PRAGMA wal_checkpoint(TRUNCATE)")'
      "execute"
    when :add_list_accounts
      raise unless tail.slice=="Mastodon.add_list_accounts(add_ids)"
      forward("mastodonAdd",env.fetch(:add))
    when :with_shard
      raise unless tail.receiver.slice=="SolidCache::Record" && tail.arguments.slice==":rack_attack" &&
        tail.block.body.body.map(&:slice)==["checkpoint(SolidCache::Record.connection)"]
      forward("withShard",forward("checkpoint",env.fetch(:checkpoint)))
    else raise tail.slice
    end
  else raise tail.slice
  end
  xs[0...-1].reverse_each do |x|
    if [Prism::IfNode,Prism::UnlessNode].include?(x.class) && x.statements.body.map(&:slice)==["return"]
      raise unless x.compact_child_nodes.size==2
      term=fork("bare",term)
    elsif x.breadth_first_search{|z|Prism::ReturnNode===z}
      raise x.slice
    end
    term=prefix(term)
  end
  term
end
env={add:lower(add.first.body,{}),checkpoint:lower(checkpoint[:node].body,{})}
plans=jobs.map do |r|
  raise unless r[:key].drop(1)==%w[instance perform] && r[:signature]==[["rest","args"]]
  raise if r[:node].body.breadth_first_search{|x|x.respond_to?(:name) && x.name==:args}
  {owner:r[:key].first,plan:lower(r[:node].body,env),source:r[:sha],index:r[:slots].last[:index]}
end
File.write("#{out}/plans.json",JSON.generate(plans))

# Preserve the source control distinction erased by the value-set plan.
def control(body,links)
  xs=body.body
  seq=xs[0...-1].map do |x|
    if [Prism::IfNode,Prism::UnlessNode].include?(x.class) && x.statements.body.map(&:slice)==["return"]
      Prism::UnlessNode===x ? "unlessEarly" : "early"
    else
      "step"
    end
  end
  t=xs.last
  seq+case t
  when Prism::IfNode then ["tail"]+control(t.statements,links)
  when Prism::CallNode
    case t.name
    when :raise then ["raise"]
    when :system then ["system"]
    when :execute then ["query"]
    when :add_list_accounts then ["send","mastodonAdd"]+links.fetch(:add)
    when :with_shard then ["send","withShard","send","checkpoint"]+links.fetch(:checkpoint)
    else raise t.slice
    end
  else raise t.slice
  end
end
calls={add:control(add.first.body,{}),checkpoint:control(checkpoint[:node].body,{})}
File.write("#{out}/control.json",JSON.generate(jobs.map{|r|[r[:key].first,control(r[:node].body,calls)]}))
