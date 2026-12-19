require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
peer=JSON.parse(File.read(base+".json"))
raise unless peer.fetch("boot")==boot && peer.fetch("evidence").size==4
peer.fetch("sources").each { |path,id| raise path unless Digest::SHA256.file(root+"/"+path).hexdigest==id }
pins={
  "rails-html-sanitizer-1.7.2/lib/rails/html/scrubbers.rb"=>"c072ce989ec18761dfb0f0b45efd92637469a8d60ede9a817faae1713571cd43",
  "loofah-2.25.3/lib/loofah/scrubber.rb"=>"e5868c01aa4742914b9615fc19a575184fd7a1a8ed947c690c528f62895f2d78",
  "loofah-2.25.3/lib/loofah/html5/scrub.rb"=>"f7088eac7480b599f032de83c8090cfbfa342dbc045b7c4f83deacd813914b46"
}
pins.each { |f,id| raise f unless Digest::SHA256.file("tmp/shopbundle/ruby/3.4.0/gems/"+f).hexdigest==id }
file="/html_scrubber.rbs"
src=File.read(base+file)
line=src.lines.grep(/^  def scrub_attributes: /)
raise unless line.one? && line.first.include?("(::Nokogiri::XML::Node node)") && line.first.end_with?(" -> untyped\n")
routes={
  each: "configured local branch, attribute_nodes.each returns receiver on normal completion without break",
  super: "PermitScrubber#scrub_attributes, initialized truthy attributes throughout, last expression scrub_css_attribute",
  style: "style missing => nil, otherwise assignment returns scrub_css RHS, Crass stringify String"
}
held=ENV["HOLD"]
FileUtils.cp_r(base,out)
unless held
  src.sub!(line.first,line.first.sub(/ -> untyped$/, " -> (::Array[::Nokogiri::XML::Attr] | ::String | nil)"))
  RBS::Parser.parse_signature(src)
  File.write(out+file,src)
end
File.write(out+".json",JSON.pretty_generate(boot:boot,peer:Digest::SHA256.file(base+".json").hexdigest,
  pins:pins,routes:routes,held:held,assumes:["standard DOM callbacks and stable super chain",
  "no attributes reset, standard Array#each and Crass stringify, no nonlocal block return"]))
