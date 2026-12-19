require_relative "withdrawals"
out=ARGV.fetch(0)
Dir.mkdir(out)
path="#{out}/ledger.tsv"
klass=Class.new do
  def title = "text"
  def cached = @value ||= 1
  attr_writer :value
end
hook=Object.new
hook.define_singleton_method(:to_s) do
  klass.define_method(:title){42}
  "other"
end
klass.define_method("prefix_#{hook}"){false}
obj=klass.new
obj.value="text"
values=[obj.title,obj.cached]
raise unless values==[42,"text"]
File.write(path,"method\tprior\ntitle\t::String\ncached\t::Integer\nother\tbool\nunknown\t::User\n")
index=Withdrawals.classify(path,"prior",{})
records={}
index.each_with_index do |r,i|
  record={"prior"=>r[:prior]}
  if i==2
    record["missing"]="branch_coverage"
  else
    record["witness"]={"case"=>"fixture-#{i}","sha256"=>Digest::SHA256.file(__FILE__).hexdigest,"normal"=>values[i]}
  end
  records[r[:key]]=record
end
File.write("#{out}/evidence.json",JSON.generate(records))
rows=Withdrawals.classify(path,"prior",records)
raise unless rows.map{|r|r[:state]}==%w[contradicted contradicted unproven pending]
File.write("#{out}/reordered.tsv",File.readlines(path).values_at(0,2,1,3,4).join)
raise unless Withdrawals.classify("#{out}/reordered.tsv","prior",records).all?{|r|r[:state]=="pending"}
p rows.map{|r|r[:state]}.tally
