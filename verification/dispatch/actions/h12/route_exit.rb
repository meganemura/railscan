require "rbs"
require "digest"
require "json"
root,archive,out=ARGV
hold=ENV["HOLD"]
pins={"extras/routes.rb"=>"d8bfa398dce807b8bebac64825b1231235505ef33e900d2e47115a28503080dd",
      "config/routes.rb"=>"da7be26acc34560cfaa7b6d25092b67731d0ab26be22e0be0616df076b9b441a",
      "extras/utils.rb"=>"2d250e68e186a9d9a34ddd92f87502f94005831ec91476a8699d0fd18a8f0de4"}
pins.each{|path,h|raise path unless Digest::SHA256.file("#{archive}/#{path}").hexdigest==h}
helpers=File.readlines("#{root}/sig/sigfactory/_route_helpers.rbs")
rows=[]
{"routes"=>%w[comment_target_url comment_target_path title_url title_path],"utils"=>%w[random_str]}.each do |model,names|
  file="sig/sigfactory/#{model}.rbs"
  sig=File.read("#{out}/#{file}")
  names.each do |name|
    deps=%w[archive_alignment ordinary_exits stable_lookup]+[name]
    if model=="routes"
      selector="story_short_id_"+name.split("_").last
      decl=helpers.select{|s|s.include?("def #{selector}:")}
      raise unless decl.one? && decl.first.end_with?(" -> ::String\n")
      deps+=["singleton_include","route_set",selector]
    else
      deps+=%w[string_concat random_bytes]
    end
    old=File.readlines("#{root}/#{file}").select{|s|s.include?("def self.#{name}:")}
    raise unless old.one? && old.first.end_with?(" -> untyped\n")
    line=old.first
    typed=line.delete_suffix("untyped\n")+"::String\n"
    raise unless [line,typed].one?{|v|sig.scan(v).one?}
    active=!deps.include?(hold)
    sig=sig.sub(typed,line)
    sig=sig.sub(line,typed) if active
    rows<<{model:,name:,deps:,active:}
  end
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/#{file}.new",sig)
  File.rename("#{out}/#{file}.new","#{out}/#{file}")
end
File.write("#{out}/route-proof.json",JSON.pretty_generate({rows:,hold:,pins:,helper_pin:Digest::SHA256.hexdigest(helpers.join),verified:false}))
