require "digest"
require "json"
require "fileutils"
require "prism"
require "rbs"
root,gems,base,prior,out=ARGV
raise if File.exist?(out)
app=root+"/app/models/html_scrubber.rb"
parent=gems+"/rails-html-sanitizer-1.7.2/lib/rails/html/scrubbers.rb"
constants=gems+"/loofah-2.25.3/lib/loofah/scrubber.rb"
pins={app=>"27ff4884f8494ca26bd2970033dfbc56096e118d23d3d4b7b8f57f0bbb02ae84",
      parent=>"c072ce989ec18761dfb0f0b45efd92637469a8d60ede9a817faae1713571cd43",
      constants=>"e5868c01aa4742914b9615fc19a575184fd7a1a8ed947c690c528f62895f2d78"}
pins.each{|p,h|raise p unless Digest::SHA256.file(p).hexdigest==h}
def method_at(path,line)
  ast=Prism.parse_file(path)
  raise unless ast.success?
  ast.value.breadth_first_search{|n|Prism::DefNode===n && n.name==:scrub && n.location.start_line==line}
end
tail=method_at(app,39).body.body.last
raise unless tail.name==:tap && Prism::ForwardingSuperNode===tail.receiver && Prism::BlockNode===tail.block
fn=method_at(parent,66)
exits={}
fn.body.breadth_first_search do |n|
  if Prism::ReturnNode===n
    raise unless n.arguments.arguments.one?
    exits[n.location.start_line]=n.arguments.arguments.first.name
  end
  false
end
last=fn.body.body.last
exits[last.location.start_line]=last.name
raise unless exits=={70=>:CONTINUE,72=>:CONTINUE,75=>:STOP,79=>:CONTINUE}
names=exits.values.uniq.map(&:to_s)
names.each{|name|raise unless File.read(constants).match?(/^ +#{name} = Object.new.freeze$/)}
deps=%w[super_chain tap no_nonlocal_exit stable_constants ordinary_object]+names
hold=ENV.fetch("HOLD","").split(",")
raise unless (hold-deps).empty?
FileUtils.cp_r(prior,out)
FileUtils.cp(prior+".json",out+".json")
file="html_scrubber.rbs"
src=File.read(base+"/"+file)
raise unless Digest::SHA256.hexdigest(src)=="9fc455cc33144c526c3fe060ce7336e1562df3467edaa83871c3e2b3eb47ac89"
if hold.empty?
  raise unless src.sub!(/^(  def scrub: .* -> )untyped$/){$1+"::Object"}
  RBS::Parser.parse_signature(src)
  File.write(out+"/"+file,src)
end
sha=Dir.chdir(out){Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+Digest::SHA256.file(p).hexdigest}.join)}
File.write(out+".sentinel.json",JSON.pretty_generate({pins:pins,sha:sha,exits:exits,requires:deps,hold:hold,
  owner:"Rails::HTML::PermitScrubber",normal:(names.map{|n|"Loofah::Scrubber::"+n} if hold.empty?),
  exact_class:("::Object" if hold.empty?),verified:false,rename:false}))
puts sha
