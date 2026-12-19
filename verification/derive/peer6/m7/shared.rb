require_relative "mint_replay"
root,prior,out=ARGV
base=pin(prior,"904a1e8fbb5d9ad534eea0ea6b094a0357b0d07593d430bca6a6517028e5788c").lines
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
edges=[]
Dir.glob("#{root}/app/**/*.rb").sort.each do |file|
  ast=Prism.parse_file(file)
  raise unless ast.success?
  todo=[ast.value]
  until todo.empty?
    n=todo.pop
    todo.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && %i[loopback? private_use_scheme? all_but_port].include?(n.name)
    raise unless file=="#{root}/app/models/oauth/client.rb" && !n.receiver && !n.block
    edges<<[n.location.start_line,n.name.to_s,n.arguments.arguments.map(&:slice)]
  end
end
raise unless edges.sort==[[200,"loopback?",["uri"]],[200,"private_use_scheme?",["uri"]],
  [212,"all_but_port",["presented_uri"]],[212,"all_but_port",["registered_uri"]],[212,"loopback?",["registered_uri"]]]
stdlib=File.join(Gem.loaded_specs.fetch("rbs").full_gem_path,"stdlib/uri/0")
get=File.read("#{stdlib}/generic.rbs")
%w[scheme userinfo hostname path query fragment].each do |key|
  raise key unless get.include?("attr_reader #{key}: String?") || get.include?("def #{key}: () -> String?")
end
parse=File.readlines("#{stdlib}/common.rbs").grep(/def self\.parse:/)
raise unless parse.one?
returns=RBS::Parser.parse_method_type(parse.first.split("parse: ").last.strip).type.return_type
types=returns.types.map{|x|"::URI::#{x}"}
raise unless types.size==10
uri=types.join(" | ")
rules={526=>["[#{Array.new(6,"::String?").join(', ')}]",[:uri,:accessors]],
       527=>[uri,[:uri]],535=>[uri,[:uri]],537=>[uri,[:uri]],
       534=>["bool",[:uri,:membership]],536=>["bool",[:uri,:membership]],
       547=>["bool?",[534,536]],550=>["bool?",[534,526]],540=>["bool",[:array]]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,edges:edges,rules:rules,
  stdlib:Dir.glob("#{stdlib}/*.rbs").sort.to_h{|p|[File.basename(p),Digest::SHA256.file(p).hexdigest]},
  assumptions:["URI.parse stock schemes, getters and no local reassignment","ordinary equality, membership, present?, Array include? and any?",
    "normal metadata rescue paths, Client lookup and no receiver replacement"]}))
[nil,:uri,:membership,:array,:accessors].each do |cut|
  slots=base.dup
  raise unless slots[569].end_with?("\t::Oauth::Client?\n")
  slots[569]=slots[569].sub(/::Oauth::Client\?$/,"self | ::Oauth::Client | nil")
  active={}
  rules.each do |i,(t,deps)|
    next if deps.include?(cut) || deps.any?{|j|rules.key?(j) && !active[j]}
    raise unless slots[i-1].split("\t").last.chomp==(i==526 ? "::Array[untyped]" : "untyped")
    slots[i-1]=slots[i-1].sub(/[^\t]+\n$/,"#{t}\n")
    active[i]=t
  end
  path="#{out}/#{cut||'all'}"
  File.write("#{path}.tsv",slots.join)
  [false,true].each do |strict|
    data=slots.drop(1).map{|l|l.chomp.split("\t")}
    unknown=->(r){strict ? r.last.include?("untyped") : r.last=="untyped"}
    p [cut,strict,data.size-data.count(&unknown),data.group_by{|l|l.take(3)}.values.map{|g|g.map(&unknown).uniq.then{|u|u.size==2 ? :partial : u.first ? :missing : :full}}.tally]
  end
end
__END__
7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890 app/models/oauth/client.rb
53d64cf64db7b83c10ead153320f1b510dcc998ab2b285428d4bcc50b1c9b810 app/models/oauth/client/metadata_document.rb
