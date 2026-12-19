require "digest"
require "json"
root=ARGV.fetch(0)
sig="#{root}/sig/sigfactory"
held=ENV.fetch("HOLD","").split(",")
file="app/helpers/hats_helper.rb"
pin=Digest::SHA256.file("#{root}/#{file}").hexdigest
raise unless pin=="7b658b0e4624d3c7cbf9329648a0a1b4367e60698d2b700fbc4a15bed2face93"
views=Dir["verification/targets/lobsters/app/views/**/*.erb"].filter_map do |f|
  raw=File.read(f)
  [f,Digest::SHA256.hexdigest(raw),raw.lines.grep(/styled_hat/)] if raw.include?("styled_hat")
end
raise unless views.size==6
deps=%w[closed_views persisted_hat stable_link string_match timestamp_present]
body=File.read("tmp/pre191.rbs")
unless held.intersect?(deps)
  body.sub!("untyped hat, untyped hl","::Hat hat, (bool | nil | ::MatchData) hl")
  body.sub!("untyped hat)","(::Hat & ::_RenderedHat) hat)")
  body+="\ninterface _RenderedHat\n  def created_at: () -> ::ActiveSupport::TimeWithZone\nend\n"
end
File.write("#{sig}/hats_helper.rbs",body)
text=File.read("tmp/pre191text.rbs")
buffer=%w[standard_concat output_buffer no_streaming no_raw_buffer]
unless held.intersect?(buffer)
  text.sub!(/^(  def concat: .* -> )untyped$/,'\1::ActionView::OutputBuffer')
  text+="\nclass ::ActionView::OutputBuffer\nend\n"
end
File.write("#{sig}/action_view/helpers/text_helper.rbs",text)
File.write("#{root}/hat191-proof.json",JSON.pretty_generate({views:,pin:,deps:,buffer:,held:}))
src=File.read("#{root}/#{file}")
rows=[]
guards={3=>%w[standard_present],17=>%w[standard_present closed_hat_text preserved_link_through_capture]}
guards.each do |line,extra|
  next if held.intersect?(deps+extra)
  offset=src.lines.take(line-1).join.bytesize+src.lines[line-1].b.rindex("hat.link")
  rows<<"#{offset}\that.link\tnonnull:::Hat"
end
File.write("#{root}/hat192.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/pre192.tsv",File.read(ENV.fetch("CLASS_ROWS","tmp/pre192.tsv")))
File.write("#{root}/hat192-proof.json",JSON.pretty_generate({views:,pin:,guards:,deps:,buffer:,held:,rows:}))
ARGV.replace([root,"pre192","hat192"])
load File.join(__dir__,"merge_sites.rb")
