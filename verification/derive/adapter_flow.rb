require_relative "bridge133"
require "open3"
root,prior,out,*cut=ARGV
raise unless Bridge133.sha("#{prior}/actual.json")=="e71e8c7aa682dd8df1f250822feb425854cb9fba4d8ee745d351dadfe26324e4"
raise unless Bridge133.sha("#{prior}/candidate.rbs")=="1b4fda00d6e40abd0eded752fe3672615e1dea476c39ba1ea70da25e0401b3c5"
a=JSON.parse(File.read("#{prior}/actual.json"))
rows=Bridge133.inventory(root)
raise unless rows.flat_map { _1[:slots].map { |s| s[:id] } }==a.map(&:first)
defs=rows.to_h { [_1[:slots].last[:index],_1] }
leaf=->(*ts) { {leaf:{types:ts}} }
fork=->(l,h) { {fork:{left:l,right:h}} }
s="::String"
lock=ARGV.fetch(3)
cut.shift
raise unless Bridge133.sha(lock)=="ada271e42a3f578e26c4efcb009f0a6f2ce2d4f5a0b2839739d30840a38b6ba8"
laws={
 dispatch:"locked defaults, no alternate targets or nonlocal return",
 sqlite:"SQLite3Adapter execute maps Result to array, no RETURNING on insert, wal_checkpoint fields integer, no batch",
 bounce:"inbound_email status enum update! success true, possible transaction rollback nil",
 headers:"ActionMailer headers(hash) delegates to Mail::Message#headers returning each_pair receiver, stable header values",
 ids:"Comment and Story mailing_list_message_id String"
}
files={"activerecord"=>%w[lib/active_record/connection_adapters/sqlite3/database_statements.rb lib/active_record/enum.rb lib/active_record/persistence.rb],
"actionmailbox"=>%w[lib/action_mailbox/base.rb app/models/action_mailbox/inbound_email.rb],
"actionmailer"=>%w[lib/action_mailer/base.rb],"mail"=>%w[lib/mail/message.rb]}
versions=File.read(lock).scan(/^    ([\w-]+) \(([^)]+)\)$/).to_h
witness=files.flat_map do |gem,paths|
  spec=Gem::Specification.find_by_name(gem,versions.fetch(gem))
  paths.map { |p| [spec.full_name,p,Bridge133.sha(File.join(spec.full_gem_path,p))] }
end
raise "adapter evidence changed" unless Digest::SHA256.hexdigest(JSON.generate(witness))=="7e2daf6f040e5499d62862c358b2b40bebe467920d66f029dc6ce3f37629c253"
plans=[]
add=lambda do |id,args,deps,t|
  r=defs.fetch(id)
  raise unless r[:signature].map(&:first)==["req"]*args.size
  plans << {id:id,args:args,deps:[:dispatch]+deps,tree:t,body:r[:body]}
end
raise unless defs.fetch(446)[:node].body.body.last.slice.include?("wal_checkpoint(TRUNCATE)")
add.call(446,["::ActiveRecord::ConnectionAdapters::SQLite3Adapter"],[:sqlite],
  fork.call(leaf.call("nil"),leaf.call("::Array[::Hash[::String, ::Integer]]")))
sql=defs.fetch(551)[:node].body.body.last.arguments.arguments.first.parts.map { raise unless Prism::StringNode===_1; _1.unescaped }.join
raise unless sql.match?(/\A\s*insert or replace into comment_stats/i) && !sql.match?(/returning/i)
add.call(551,[],[:sqlite],leaf.call("[ ]"))
bounce=leaf.call("true","nil")
add.call(447,[],[:bounce],bounce)
add.call(452,[],[:bounce],fork.call(bounce,leaf.call("nil")))
%w[Comment Story].each do |owner|
  row=rows.find { _1[:key]==["::"+owner,"instance","mailing_list_message_id"] }
  raise unless a.fetch(row[:slots].last[:index]).last==s
end
add.call(474,[],[:headers,:ids],leaf.call("::Hash[::String, ::String | ::Array[::String]]"))
Dir.mkdir(out)
file="#{out}/trees.json"
File.write(file,JSON.generate(plans.map { _1[:tree] }))
rule="#{__dir__}/ActionTree.lean"
log,ok=Open3.capture2e("lean","--run",rule,file)
raise log unless ok.success?
bounds=JSON.parse(log.lines.last)
raise unless bounds.size==plans.size
text=File.read("#{prior}/candidate.rbs")
plans.zip(bounds).each do |p,ts|
  next unless (p[:deps].map(&:to_s)&cut).empty?
  r=defs.fetch(p[:id])
  owner,side,name=r[:key]
  ret=ts.join(" | ")
  p[:result]=ret
  r[:slots].zip(p[:args]+[ret]).each do |slot,t|
    idx=slot[:index]
    raise if a[idx].last
    a[idx][1]=t
  end
  text << "#{owner.end_with?("Helper") ? "module" : "class"} #{owner}\n  def #{side=="singleton" ? "self." : ""}#{name}: (#{p[:args].join(", ")}) -> (#{ret})\nend\n"
end
File.write("#{out}/actual.json",JSON.generate(a))
File.write("#{out}/candidate.rbs",text)
File.write("#{out}/adapter.json",JSON.pretty_generate({versions:witness,plans:plans,laws:laws,cut:cut,rule:Bridge133.sha(rule),verified:[]}))
p a.count(&:last)
