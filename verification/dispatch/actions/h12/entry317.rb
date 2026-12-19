require "prism"
require "json"
require_relative "inputs238"
root=ARGV.fetch(0)
src,_,_,pins=Inputs238.read(root,"verify230")
path="app/models/mod_note.rb"
tree=Prism.parse(src.fetch(path)).value
defs=tree.statements.body.first.body.body.grep(Prism::DefNode)
target=defs.find{|d|d.name==:create_without_dupe!}
raise unless target.receiver.slice=="self"
klass=Class.new
klass.class_eval(target.slice,path,target.location.start_line)
# No Rails or database necessary: only the early return runs.
foreign=Struct.new(:moderator,:note).new(:mod,"text")
actor=Struct.new(:mod_notes).new([foreign])
actual=klass.create_without_dupe!({user:actor,moderator: :mod,note:"text"})
raise unless actual.equal?(foreign) && !actual.is_a?(klass)
source=File.read("#{root}/sig/sigfactory/mod_note.rbs")
held=ENV.fetch("HOLD","").split(",")
rows=[]
defs.each do |d|
  d.body.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==target.name
      raise if n.receiver || n.block || !n.arguments.arguments.one?
      arg=n.arguments.arguments.first
      raise unless Prism::KeywordHashNode===arg && arg.elements.all?{|p|Prism::AssocNode===p && Prism::SymbolNode===p.key}
      pairs=arg.elements.to_h{|p|[p.key.unescaped,p.value]}
      raise unless pairs.size==arg.elements.size
      subject=pairs.fetch("user")
      route=case subject.slice
      when "story.user" then "story_association"
      when "sender" then "invitation_association"
      when "user","redeemer"
        sig=source.lines.find{|l|l.include?("def self.#{d.name}:")}
        "typed_parameter" if sig&.match?(/\(::User\?? #{subject.slice}[,)]/)
      end
      deps=%w[unchanged_self_dispatch scalar_hash user_mod_notes last_type create_bang stable_control]+[route].compact
      rows<<{caller:d.name,line:n.location.start_line,offset:n.location.start_offset,subject:subject.slice,
             route:,deps:,active:!!route && !held.intersect?(deps),terminal:d.body.body.last.equal?(n)}
    end
    false
  end
end
raise unless rows.size==10
File.write("#{root}/entry317.json",JSON.pretty_generate({pins:,path:,official:false,
  public_entry:"contradicted",witness:"Struct(:mod_notes) with matching foreign record",rows:}))
p rows.group_by{|r|r[:route]}.transform_values{|rs|[rs.count{|r|r[:active]},rs.size]}
