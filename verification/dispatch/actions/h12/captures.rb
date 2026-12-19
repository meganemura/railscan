require "prism"
require "json"
require "digest"
out=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
file="app/controllers/avatars_controller.rb"
src=File.read("#{out}/#{file}")
pin=Digest::SHA256.hexdigest(src)
raise unless pin=="72e6da876f07d616a1a36f51bc50ec7b8aa129cfe0c95fa6efba53c304f507ea"
sig=File.read("tmp/pre-string.rbs")
unless held.include?("delegate")
  raise unless sig.sub!("  def to_s: ","  def to_s: () -> ::String | ")
end
File.write("#{out}/sig/sigfactory/action_controller/parameters.rbs",sig)
m=Prism.parse(src).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:show}
assign,convert,guard,*tail=m.body.body
scan=assign.value.receiver
raise unless scan.name==:scan && assign.value.name==:first && convert.slice=="size = size.to_i"
needs=%w[delegate string_scan mandatory_groups array_first ordinary_unpack]
paths=%w[no_rebind nil_to_zero frozen_sizes no_zero standard_include raises]
rows=[]
if (held & needs).empty?
  rows<<[scan.arguments.location.start_offset,scan.arguments.slice,"pair_scan"]
  if (held & paths).empty?
    tail.each do |stmt|
      stmt.breadth_first_search do |n|
        rows<<[n.location.start_offset,n.slice,"guarded_string"] if Prism::LocalVariableReadNode===n && n.name==:username
        false
      end
    end
  end
end
File.write("#{out}/captures.tsv",rows.empty? ? "" : [file,*rows.map{|r|r.join("\t")}].join("\n")+"\n\n"+src)
File.write("#{out}/captures.json",JSON.pretty_generate({file:,pin:,held:,needs:,paths:,rows:,guard:guard.slice,verified:false}))
