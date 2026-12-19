load File.join(__dir__,"cache208.rb")
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
file="app/helpers/application_helper.rb"
src=File.read("#{root}/#{file}")
raise unless Digest::SHA256.hexdigest(src)=="fe1e8010470fe0417487bcf12b3d24187d8f7fec2b9e086a915f8eb6334e32fb"
sig="#{root}/sig/sigfactory/application_helper.rbs"
body=File.read(sig)
rows=[]
proof=[]
[[127,"render"],[176,"render"],[177,"self_or_mod"],[181,"render"]].each do |line,name|
  deps=line==127 ? %w[closed_link_post render_string] : %w[closed_check view_user user_self render_string users_helper_included]
  deps+=%w[view_dispatch no_shadow]
  active=!deps.intersect?(held)
  offset=src.lines.take(line-1).join.bytesize+src.lines[line-1].index(name)
  owner=name=="render" ? "ActionView::Helpers::RenderingHelper" : "UsersHelper"
  proof<<{line:,name:,owner:,offset:,deps:,active:}
  next unless active
  type=name=="render" ? "(partial: ::String, ?locals: untyped) -> ::String" : "(::User, ::User?) -> bool?"
  body+="\ninterface ::_HostPartial#{line}\n  def #{name}: #{type}\nend\n"
  rows<<"#{offset}\thost:#{name}\t::_HostPartial#{line}"
end
if proof.first[:active]
  body.sub!(/^  def link_post: .*$/,"  def link_post: (::String, ::String, ?::Hash[::Symbol, ::String?]) -> ::String")
end
File.write(sig,body)
File.write("#{root}/host211-proof.json",JSON.pretty_generate({proof:,held:}))
File.write("#{root}/host211.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/pre211.tsv",File.read("tmp/pre211.tsv"))
ARGV.replace([root,"pre211","host211"])
load File.join(__dir__,"merge_sites.rb")
