require_relative "mint_replay"
require "open3"
root,prior,out=ARGV
base=pin(prior,"637350205f4ba550677255316d96054cb30af20b51e446ed59f79965664ea8b8").lines
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
calls=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |file|
  ast=Prism.parse_file(file)
  raise unless ast.success?
  stack=[ast.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n
    next unless %i[script_origins script_hashes parse_environment registration_response before_and_after_for].include?(n.name) ||
      n.receiver&.slice=="EmbedProvider" && [:new,:match,:allows?,:parse].include?(n.name)
    path=file.delete_prefix("#{root}/")
    raise path unless pins.key?(path)
    calls<<[n.name,path,n.location.start_line,n.slice]
  end
end
raise calls.inspect unless calls.map(&:first).sort==%i[allows? before_and_after_for match parse_environment registration_response script_hashes script_origins]
log,ok=Open3.capture2e("lean",File.join(__dir__,"Containers.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
json="::oauth_json_value"
txt="::String"
strings="::Array[::String]"
provider="::EmbedProvider"
providers="::Array[::EmbedProvider]"
score="(::Integer | ::Float)"
rules={
  320=>["::Array[#{json}]?",[:json]],
  344=>[strings,[345,:map]],345=>[txt,[:importmap]],346=>[txt,[:importmap]],347=>[strings,[346,:origin,:filter_map]],
  542=>["{ client_id: ::String, client_id_issued_at: ::Integer, ?client_name: ::String, redirect_uris: #{json}, grant_types: #{strings}, response_types: #{strings}, token_endpoint_auth_method: ::String }",[:registered,:compact,:json]],
  816=>["[#{score}, #{score}]",[:score,:numeric]],
  323=>["[::String?, #{json}]",[:json,:env,:account]],319=>["::String?",[323]],
  306=>[json,[320,323]],315=>[json,[306,:array_conversion]],309=>[json,[315]],
  316=>["{ name: ::String, hosts: #{strings}, path_prefix: ::String, attributes: #{strings}? }?",[315,310,:normalize]],
  307=>[providers,[316,306,:filter_map,:new]],321=>["::EmbedProvider::Resolution",[322,323,307,:cache]],
  303=>[providers,[321,307,:frozen]],311=>["bool",[321]],313=>["::EmbedProvider?",[303,314,317,284,:find]],
  304=>["bool",[:nil_test]],308=>[txt,[:digest]],285=>["::URI::HTTPS",[317,:provider_calls]],
  284=>["bool",[285,288,298,:membership]],305=>["::String?",[:scrubber]],314=>["::String?",[305,:scrubber]],318=>["::String?",[314,:provider_calls]],
  289=>["#{strings}?",[316,:new]],290=>[strings,[316,:new]],291=>[txt,[316,:new]],292=>[txt,[316,:new]],
  286=>[strings,[289,:frame]],288=>[strings,[290,296,:frame]],294=>[txt,[291,:frame]],299=>[txt,[292,:frame]],
  287=>[strings,[288,:map]],312=>["::Array[::String] | ::Array[:none] | nil",[311,303,287,:flat_map]]
}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,calls:calls,rules:rules,
  assumptions:["closed app including helper and concern dispatch; no untracked constructors, writes or changes to cached arrays/entries",
    "default JSON decoder and persisted account configuration, ENV text or missing, standard map/filter_map/find and coercions",
    "Nokogiri attribute String or nil, HTTP(S) origin text, importmap JSON string",
    "registration returned a valid saved record, uid, timestamps and JSON redirects present, ordinary compact",
    "Leaf position Float, ungrouped minimum/maximum/pluck, stock operations, moving is an Array with Integer count"]}))
[nil,:json,:new,:frame,:score,:registered,:importmap,:provider_calls].each do |cut|
  slots=base.dup
  active={}
  loop do
    count=active.size
    rules.each do |i,(ty,deps)|
      next if deps.include?(cut) || deps.any?{|j|rules.key?(j) && !active[j]}
      active[i]=ty
    end
    break if active.size==count
  end
  raise (rules.keys-active.keys).inspect if !cut && active.size!=rules.size
  active.each do |i,ty|
    raise i.inspect unless slots[i-1].split("\t").last.include?("untyped")
    slots[i-1]=slots[i-1].sub(/[^\t]+\n$/,"#{ty}\n")
  end
  File.write("#{out}/#{cut||'all'}.tsv",slots.join)
  [false,true].each do |strict|
    data=slots.drop(1).map{|l|l.chomp.split("\t")}
    unknown=->(r){strict ? r.last.include?("untyped") : r.last=="untyped"}
    p [cut,strict,data.size-data.count(&unknown),data.group_by{|l|l.take(3)}.values.map{|g|g.map(&unknown).uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
  end
end
__END__
2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408  db/schema.rb
b9c2a1a362d066a43ac8fcc9cbe7a9c58b1439e28dc531b6c46dd635d17210dc  app/models/account.rb
8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec  app/models/embed_provider.rb
6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca  app/models/leaf.rb
27ff4884f8494ca26bd2970033dfbc56096e118d23d3d4b7b8f57f0bbb02ae84  app/models/html_scrubber.rb
03e80410a78f3c46e301dafa6e76c96b3911e37402ee6e63cae516116f46833a  app/models/concerns/positionable.rb
7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890  app/models/oauth/client.rb
75485d21f63d4aef412f3982b4d09a9624b4f7b872fef6da152fa886a463bdfd  app/controllers/oauth/clients_controller.rb
85af5dfd81da686f06120c0bff24052b5871bef8f48583b22ef61ee1c4548369  app/controllers/concerns/inline_script_hashes.rb
