require "json"
require "prism"
require_relative "inputs238"
root=ARGV.fetch(0)
src,_,_,pins=Inputs238.read(root,"verify230")
sponge=File.read("tmp/ix136/extras/sponge.rb")
sha=Digest::SHA256.hexdigest(sponge)
raise unless sha=="54d0301602dc988643b53c59937e6703a2a94cc6ed1e13f8acd67b0bc500a0a2"
calls=[]
src.each do |path,body|
  tree=Prism.parse(body)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && %i[cache_avatar! content_type_for fetched_avatar].include?(n.name)
      calls<<[path,n.location.start_line,n.slice]
    end
    false
  end
end
calls.sort_by!{|r|r[1]};p calls
raise unless calls.map(&:last)==["u.fetched_avatar(size)","cache_avatar!(u, size, av)","content_type_for(av)"]
held=ENV.fetch("HOLD","").split(",")
common=%w[stable_lookup ordinary_control]
size=common+%w[scan_captures core_to_i]
image=common+%w[default_get sponge_redirect net_body presence]
private_deps=%w[closed_private no_local_rebind]
proof=[]
%w[avatars_controller user].each do |klass|
  sig=File.read("tmp/pre307-#{klass.split("_").first}.rbs")
  rules=if klass=="user"
    [["fetched_avatar","} -> untyped","} -> ::String?",image]]
  else
    [["cache_avatar!","untyped size","::Integer size",size+private_deps],
     ["cache_avatar!","untyped image","::String image",image+private_deps+%w[raise_exits]],
     ["content_type_for","untyped data","::String data",image+private_deps+%w[raise_exits]]]
  end
  rules.each do |name,before,after,deps|
    line=sig.lines.select{|s|s.include?("def #{name}:")}
    raise unless line.one? && line.first.scan(before).size==1
    active=!held.intersect?(deps)
    proof<<{name:,before:,after:,deps:,active:}
    sig.sub!(line.first,line.first.sub(before,after)) if active
  end
  File.write("#{root}/sig/sigfactory/#{klass}.rbs",sig)
end
File.write("#{root}/avatar307.json",JSON.pretty_generate({pins:,sha:,calls:,proof:}))
