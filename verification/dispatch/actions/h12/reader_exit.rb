require "digest"
require "json"
require "rbs"
root,out=ARGV
pins={"app/models/search.rb"=>"e5a770d7218b0b8eab8de38d9416699c2fc1c78f79cac53a2fac509d817ea02d","app/controllers/search_controller.rb"=>"c88bc4d3499fd321ecfc5b01206e0a44c4c7f7fca93ea3f01fef54990f6a8ebc"}
pins.each{|p,h|raise unless Digest::SHA256.file("#{root}/#{p}").hexdigest==h}
entries=Dir["#{root}/app/**/*.rb"].flat_map{|path|File.readlines(path).each_with_index.filter_map{|s,i|[path,i+1,s.strip] if s.include?("Search.new(")}}
raise unless entries.size==2 && entries.all?{|p,_,_|p.end_with?("/controllers/search_controller.rb")}
file="sig/sigfactory/search.rbs"
sig=File.read("#{root}/#{file}")
common=%w[completed_new closed_entries no_leak_before_write no_rebinding stable_lookup]
held=ENV.fetch("HOLD","").split(",")
rows={"what"=>["(:stories | :comments)",%w[stable_keys string_symbol]],
      "order"=>["(:newest | :relevance | :score)",%w[stable_keys string_symbol]],
      "page"=>["::Integer",%w[standard_to_i]],
      "q"=>["(nil | bool | ::String | ::Integer | ::Float | ::ActionDispatch::Http::UploadedFile)",%w[standard_permit default_request]],
      "searcher"=>["::User?",%w[authenticated_user]]}.map do |name,(type,extra)|
  deps=common+extra+[name]
  active=(deps&held).empty?
  old="def #{name}: () ?{ (?) -> untyped } -> untyped"
  raise name unless sig.scan(old).one?
  sig=sig.sub(old,old.delete_suffix("untyped")+type) if active
  {name:,type:,deps:,active:}
end
RBS::Parser.parse_signature(sig)
File.write("#{out}/#{file}.new",sig)
File.rename("#{out}/#{file}.new","#{out}/#{file}")
File.write("#{out}/reader-proof.json",JSON.pretty_generate({pins:,entries:,rows:,held:,verified:false}))
