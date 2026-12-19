require "digest"
require "json"
require "prism"
out,base=ARGV
held=ENV.fetch("HOLD","").split(",")
src=File.read("#{out}/app/models/mod_note.rb")
pin=Digest::SHA256.hexdigest(src)
raise unless pin=="71e26e211122c62b944fd5d33536b8c75dda5075c195e1145714a93a83524edd"
user=File.read("#{out}/app/models/user.rb")
m=Prism.parse(user).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:good_riddance?}
user_pin=Digest::SHA256.hexdigest(m.slice)
raise unless user_pin=="a333dbe03509d93e57fab89aa10ab5abe77accb02bb1195832a756fba81f1be2"
builder=JSON.parse(File.read("#{out}/builders.json")).find{|r|r["pin"]==user_pin && r["local"]=="reasons" && r["path"]=="app/models/user.rb"}
args=builder && builder["active"] && (held & %w[closed_held user_entry]).empty?
rows={}
needs=%w[closed_hash_calls user_mod_notes ordinary_last scalar_create stable_dispatch]
Prism.parse(src).value.breadth_first_search do |n|
  if Prism::DefNode===n && n.receiver && (n.name==:create_without_dupe! || n.body.body.last.slice.start_with?("create_without_dupe!("))
    rows[n.name.to_s]=[n.name==:tattle_on_invited ? "::ModNote?" : "::ModNote",needs,n.location.start_line]
  end
  false
end
raise unless rows.size==9
rows["good_riddance?"]=["::ModNote?",needs+%w[held_dispatch],m.location.start_line]
edits=[]
%w[user mod_note].each do |model|
  s=File.readlines("#{base}/#{model}.rbs").map do |line|
    name=line[/\bdef (?:self\.)?([^: ]+):/,1]
    next line unless rows.key?(name)
    type,deps,_=rows.fetch(name)
    result=line.dup
    result.sub!(/ -> untyped$/, " -> #{type}") if (held & deps).empty?
    result.sub!("untyped user, untyped reasons","::User user, ::Array[::String] reasons") if args && name=="tattle_on_held!"
    edits<<[model,line,result] if result!=line
    result
  end
  File.write("#{out}/sig/sigfactory/#{model}.rbs",s.join)
end
File.write("#{out}/note-flow.json",JSON.pretty_generate({pin:,user_pin:,builder:,args:,rows:,edits:,held:,verified:false}))
p edits.length
