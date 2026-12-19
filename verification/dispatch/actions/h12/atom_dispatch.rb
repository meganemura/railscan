require "prism"
require "json"
require "digest"
require "rbs"
base,out,lib=ARGV
$LOAD_PATH.unshift(File.expand_path(lib))
require "parslet"
held=ENV.fetch("HOLD","").split(",")
rows=[]
root="sig/sigfactory/parslet"
pins={"parslet.rb"=>"b272b79bd151a34842d3c8218e5f4330558745ffee24755254505572d10735e2",
      "parslet/atoms/dsl.rb"=>"0d1b428abf54deaa3ee059b300ba9b78f3f77fadd3cb3e430839b4db35927d7f",
      "parslet/atoms/alternative.rb"=>"f092d64ad6ed9c62a48caae791d346c11f8b3fba7775d035bfad9856cd37345c",
      "parslet/atoms/sequence.rb"=>"a2c0b1df5e1fcf4defa2dae5f25b6c86786ff244b59d12b247e64064211076ae"}
pins.each{|p,d|raise unless Digest::SHA256.file("#{lib}/#{p}").hexdigest==d}
type="::Parslet::Atoms::Base"
{Parslet::Atoms::DSL=>"atoms/dsl",Parslet::Atoms::Alternative=>"atoms/alternative",Parslet=>nil}.each do |owner,suffix|
  path=[root,suffix].compact.join("/")+".rbs"
  source=path.delete_prefix("sig/sigfactory/").sub(/rbs$/,"rb")
  tree=Prism.parse_file("#{lib}/#{source}").value
  sig=File.readlines("#{base}/#{path}").map do |line|
    next line unless line =~ /def (self\.)?`?([^:`]+)`?: .* -> untyped$/
    singleton,name=$1,$2
    next line if owner==Parslet && !%w[str any match].include?(name)
    next line if owner==Parslet::Atoms::Alternative && name!="|"
    method=singleton ? owner.method(name) : owner.instance_method(name)
    file,start=method.source_location
    raise unless File.identical?(file,"#{lib}/#{source}")
    node=tree.breadth_first_search{|n|Prism::DefNode===n && n.name.to_s==name && n.location.start_line==start}
    body=node.body.body
    if name=="match"
      raise unless body.size==2 && body.first.slice=="return DelayedMatchConstructor.new unless str"
      call=body.last.arguments.arguments.first
    else
      raise unless body.one?
      call=body.first
    end
    raise unless Prism::CallNode===call && call.name==:new
    recv=call.receiver.slice
    klass=case recv
    when "self.class" then owner
    when /\AAtoms::/ then Parslet.const_get(recv)
    else Object.const_get(recv)
    end
    raise unless klass < Parslet::Atoms::Base && klass.method(:new).owner==Class
    deps=[source,klass.name,"stable_lookup","standard_new","closed_atom_subclasses"]
    active=(deps&held).empty?
    rows<<{owner:owner.name,singleton:!!singleton,name:,start:,recv:,target:klass.name,deps:,active:}
    next line unless active
    if name=="match"
      line.sub("(?untyped str)","(::String str)").sub(/untyped$/,type)+"    | "+line.split(": ",2).last
    else
      line.sub(/untyped$/,type)
    end
  end.join
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{path}",sig)
end
File.write("#{out}/atom-proof.json",JSON.pretty_generate({rows:,held:,pins:,verified:false}))
p rows.count{|r|r[:active]}
