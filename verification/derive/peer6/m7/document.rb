require_relative "mint_replay"
require "open3"
root,prior,out=ARGV
base=pin(prior,"bbb68dae41bb3f71a33d26ad48fdaa558acc436a5702497d4eff73dd6c3f3d1b").lines
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
sites=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |path|
  tree=Prism.parse_file(path)
  raise unless tree.success?
  todo=[tree.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n
    next unless (n.receiver&.slice=="Oauth::ClientMetadataDocument" && [:new,:url?].include?(n.name)) ||
      n.name==:refresh_metadata_document
    file=path.delete_prefix("#{root}/")
    raise file unless pins.key?(file)
    sites<<[n.location.start_line,n.slice]
  end
end
raise sites.inspect unless sites.sort.map(&:first)==[16,22,48,56,62]
raise unless base[570].end_with?("\t::oauth_request_value\n")
log,ok=Open3.capture2e("lean",File.join(__dir__,"Document.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
json="::oauth_json_value"
map="::Hash[::String, #{json}]"
rules={
  597=>["::oauth_request_value",[:requests,571]],598=>["bool",[:string_test]],
  583=>["::String",[:origin,598,:stored_uid]],593=>["::String",[583,:frame]],
  586=>[map,[:json]],577=>[map,[586,:private]],588=>[map,[586,:private]],
  578=>["bool",[:predicate]],576=>["{ name: ::String?, redirect_uris: #{json} }",[586,:presence]]
}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({sites:sites,pins:pins,rules:rules,
  conditions:["closed app calls, ordinary string tests","persisted uid string and no reassignment","no alternate construction or field modification",
  "default JSON parser, string keys, no object hooks","unchanged hash, standard presence and equality, ordinary JSON access"]}))
[nil,:requests,:origin,:stored_uid,:json,:private].each do |cut|
  slots=base.dup
  active={}
  rules.each do |i,(ty,deps)|
    next if deps.include?(cut) || deps.any?{|j|rules.key?(j) && !active[j]}
    raise unless slots[i-1].split("\t").last.chomp==(i==586 ? "::Hash[untyped, untyped]" : "untyped")
    slots[i-1]=slots[i-1].sub(/[^\t]+\n$/,"#{ty}\n")
    active[i]=ty
  end
  File.write("#{out}/#{cut||'all'}.tsv",slots.join)
  [false,true].each do |strict|
    data=slots.drop(1).map{|l|l.chomp.split("\t")}
    unknown=->(r){strict ? r.last.include?("untyped") : r.last=="untyped"}
    p [cut,strict,data.size-data.count(&unknown),data.group_by{|l|l.take(3)}.values.map{|g|g.map(&unknown).uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
  end
end
__END__
e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74 app/models/oauth/client_metadata_document.rb
53d64cf64db7b83c10ead153320f1b510dcc998ab2b285428d4bcc50b1c9b810 app/models/oauth/client/metadata_document.rb
9fa4ef0dbfbb72e702b17d058e0cc8e64be969fd77f3f39dbde333bbdd2d127d app/controllers/oauth/authorizations_controller.rb
2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408 db/schema.rb
