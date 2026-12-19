# No network or app boot. The claim is about finite normal derivations.
require "digest"
require "json"
require "rbs"
require "prism"
path,rbs,out=ARGV
sha=->(p){Digest::SHA256.file(p).hexdigest}
raise unless sha[path]=="54d0301602dc988643b53c59937e6703a2a94cc6ed1e13f8acd67b0bc500a0a2"
tree=Prism.parse_file(path)
raise unless tree.success?
names=%i[fetch try_fetch get post]
defs=tree.value.breadth_first_search{|n|Prism::ClassNode===n && n.name==:Sponge}.body.body.grep(Prism::DefNode).select{|m|names.include?(m.name)}
raise unless defs.map(&:name)==names
tail=defs.first.body.body.last
raise unless Prism::CaseNode===tail && tail.predicate.slice=="res" && tail.else_clause.nil?
success,redirect=tail.conditions
raise unless success.conditions.map(&:slice)==["Net::HTTPSuccess"] && success.statements.body.last.slice=="res"
raise unless redirect.conditions.map(&:slice)==["Net::HTTPRedirection"]
calls=[]
returns=[]
defs.each do |m|
  m.body.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:fetch
      raise unless n.receiver.nil?
      calls<<[m.name,n.location.start_line]
    elsif Prism::ReturnNode===n
      raise unless n.slice=="return nil"
      returns<<n.location.start_line
    end
    false
  end
end
raise unless calls.map(&:first)==names && returns.size==2
raise unless redirect.statements.body.last.name==:fetch
# F(X) = success union nil union X. A finite return has finite call depth.
steps=[[]]
loop do
  next_set=steps.last | ["::Net::HTTPSuccess","nil"]
  break if next_set==steps.last
  steps<<next_set
end
common=%w[fetch complete_fetch_dispatch standard_case_constants no_hidden_exit unchanged_success_binding]
held=ENV["HOLD"].to_s.split(",")
text=File.read(rbs)
rows=names.map do |name|
  deps=common+[name.to_s]
  lost=deps & held
  if lost.empty?
    raise unless text.sub!(/(  def #{name}: .* -> )untyped$/){$1+"::Net::HTTPSuccess?"}
  end
  {name:,deps:,lost:}
end
RBS::Parser.parse_signature(text)
File.write(out,text)
File.write(out+".json",JSON.generate({inputs:[sha[path],sha[rbs]],steps:,calls:,returns:,rows:,verified:false,rename:false}))
p rows.select{|x|x[:lost].empty?}.map{|x|x[:name]}
