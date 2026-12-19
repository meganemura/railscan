require "json"
require "digest"
require "rbs"
base,out,gems,lib,report=ARGV
pins={
  "#{gems}/activerecord-8.1.4.1/lib/active_record/scoping/named.rb"=>"51e212ad2df59ce030e1e7611d01d349e13fe2c367b0b2c9dea518009a9471b2",
  "#{gems}/activerecord-8.1.4.1/lib/active_record/relation/delegation.rb"=>"5aea17891bd27a8999b404b78ea6939d17641235e4eb0d0579a5cb906124ffc8",
  "#{gems}/actionpack-8.1.4.1/lib/abstract_controller/callbacks.rb"=>"618d391e797c8eda595353c72d192078399c50155f3117953d0583833ccc41ad",
  "#{lib}/parslet.rb"=>"b272b79bd151a34842d3c8218e5f4330558745ffee24755254505572d10735e2",
  "#{lib}/parslet/parser.rb"=>"41b3cb61a503ba935516b269e66a154dd8104e4afbaab1fd0eff9cc4e1c2ae9c"}
pins.each{|path,h|raise path unless Digest::SHA256.file(path).hexdigest==h}
pins[report]=Digest::SHA256.file(report).hexdigest
held=ENV.fetch("HOLD","").split(",")
sites=Hash.new{|h,k|h[k]=[]}
JSON.parse(File.read(report)).fetch("files").each do |f|
  next unless f["kind"]=="ruby"
  f["calls"].each do |c|
    next unless c["method_decls"]&.one?
    sites[c["method_decls"].first]<<[f["path"],c["start"],c["arguments"]&.map{|a|a["node"]}]
  end
end
rows=[]
{
  "active_record/scoping/named/class_methods"=>["::ActiveRecord::Scoping::Named::ClassMethods#","::Symbol?",%w[relation_generator mutex module_eval define_method]],
  "parslet/class_methods"=>["::Parslet::ClassMethods#","::Symbol",%w[define_method]],
  "parslet/parser"=>["::Parslet::Parser.","::Symbol",%w[define_method]],
  "abstract_controller/callbacks/class_methods"=>["::AbstractController::Callbacks::ClassMethods#","::Array[(::Symbol | ::Proc)]",%w[insert_callbacks array_each no_callback_list_mutation]]
}.each do |path,(prefix,type,deps)|
  file="sig/sigfactory/#{path}.rbs"
  sig=File.readlines("#{base}/#{file}").map do |line|
    next line unless line =~ /def (?:self\.)?(scope|rule|root|\w+_action): .* -> untyped$/
    name=$1
    id=prefix+name
    inputs=sites[id]
    next line if inputs.empty?
    needs=deps+["stable_lookup",id]
    active=(held&needs).empty?
    rows<<{id:,inputs:,needs:,type:,active:}
    next line unless active
    edit=line.sub(/untyped$/,type)
    if name.end_with?("_action")
      raise unless inputs.all?{|_,_,args|args.all?{|a|a=="sym"}}
      edit=edit.sub(/\*\^\(instance, .*? names,/,"*::Symbol names,")
      edit=edit.sub("*untyped names)", "*::Symbol names, **untyped)")
      raise unless edit.include?("*::Symbol names")
      edit+="    | "+line.split(": ",2).last
    end
    edit
  end.join
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{file}",sig)
end
File.write("#{out}/macro-proof.json",JSON.pretty_generate({pins:,rows:,held:,verified:false}))
p rows.to_h{|r|[r[:id],r[:inputs].size]}
