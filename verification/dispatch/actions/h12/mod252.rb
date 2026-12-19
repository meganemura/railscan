require "json"
require "prism"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,files,_,pins=Inputs238.read(root,"verify230")
edges=[]
sources.each do |path,src|
  next unless src.include?("create_without_dupe!")
  f=files.find{|x|x["path"]==path}
  Prism.parse(src).value.breadth_first_search do |c|
    next false unless Prism::CallNode===c && c.name==:create_without_dupe!
    loc=c.location
    matches=f["calls"].select{|e|e["method_name"]==c.name.to_s && e["start"].values_at("line","column")==[loc.start_line,loc.start_column] && e["end"].values_at("line","column")==[loc.end_line,loc.end_column]}
    abort unless matches.one? && matches.first["kind"]=="typed" && matches.first["method_decls"]==["::ModNote.create_without_dupe!"]
    kw=c.arguments.arguments
    abort unless kw.one? && Prism::KeywordHashNode===kw.first
    fields=kw.first.elements.to_h{|e|[e.key.unescaped,e.value.slice]}
    abort unless [%w[moderator note user],%w[created_at moderator note user]].include?(fields.keys.sort)
    edges<<{path:,line:loc.start_line,fields:}
    false
  end
end
abort unless edges.size==10
needs=%w[closed_entries forwarding_closed stable_lookup ordinary_user_roles note_string current_time keyword_packing]
held=ENV.fetch("HOLD","").split(",") & needs
body=File.read("tmp/pre252.rbs")
type="{ moderator: ::User?, user: ::User?, note: ::String, ?created_at: ::ActiveSupport::TimeWithZone | ::Time }"
old="def self.create_without_dupe!: (untyped attrs)"
abort unless body.scan(old).one?
body.sub!(old,old.sub("untyped",type)) if held.empty?
File.write("#{root}/sig/sigfactory/mod_note.rbs",body)
File.write("#{root}/mod252-proof.json",JSON.pretty_generate({needs:,held:,edges:,pins:,type:}))
