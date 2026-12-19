require "digest"
require "json"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
sig="#{root}/sig/sigfactory"
file="app/controllers/login_controller.rb"
src=File.read("#{root}/#{file}")
pin=Digest::SHA256.hexdigest(src)
raise unless pin=="2742f2680b9df36d210e94ffff164b34dae860bff1664cf24192724bacc55a36"
rack=File.read("tmp/pre201rack.rbs")
app=File.read("tmp/pre201.rbs")
note=File.read("tmp/pre201note.rbs")
header=%w[rack_header_string unchanged_env standard_referer]
entry=header+%w[fresh_action no_prior_referer no_controller_reuse]
rack.sub!(/^(  def referer: .* -> )untyped$/,'\1::String?') unless held.intersect?(header)
app.sub!(/^(  def index: .* -> )untyped$/,'\1::String?') unless held.intersect?(entry)
rows=[]
proof=[]
{"Banned"=>[67,115,117],"Held"=>[71,118,120],"Deactivated"=>[76,121,123]}.each do |kind,(origin,handler,line)|
  exception="Login#{kind}Error"
  name="tattle_on_#{kind.downcase}_login"
  raise unless src.lines[origin-1].strip=="raise #{exception}" && src.lines[handler-1].strip=="rescue #{exception}"
  needs=%W[closed_#{name} standard_raise stable_user user_or_nil no_early_#{exception} distinct_exceptions]
  active=!held.intersect?(needs)
  offset=src.lines.take(line-1).join.bytesize+src.lines[line-1].index("(user)")+1
  proof<<{name:,origin:,handler:,line:,offset:,needs:,active:}
  next unless active
  rows<<"#{offset}\tuser\tnonnull:::User"
  raise unless note.sub!("def self.#{name}: (untyped user)","def self.#{name}: (::User user)")
end
File.write("#{sig}/rack/request/helpers.rbs",rack)
File.write("#{sig}/login_controller.rbs",app)
File.write("#{sig}/mod_note.rbs",note)
File.write("#{root}/login201-proof.json",JSON.pretty_generate({pin:,held:,header:,entry:,proof:,other_write:129,render_only:130,guard:47}))
File.write("#{root}/login201.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/pre201.tsv",File.read("tmp/pre201.tsv"))
ARGV.replace([root,"pre201","login201"])
load File.join(__dir__,"merge_sites.rb")
