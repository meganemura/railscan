require_relative "mint_replay"
root,prior,out=ARGV
slots=pin(prior,"4b54d8f272dc49c14844177709bb6f172be231435c1926042eca1c20193115ae").lines
pins=DATA.readlines.to_h{|l|s,p=l.split;[p,s]}
pins.each{|p,s|pin("#{root}/#{p}",s)}
calls=[]
Dir.glob("#{root}/{app,test,lib}/**/*.rb").sort.each do |file|
  tree=Prism.parse_file(file)
  raise file unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && %i[attach_images load_markdown_page load_section localize_ref_links with_attachment].include?(n.name)
    raise file unless file=="#{root}/app/models/demo_content.rb" && !n.receiver
    calls << [n.name,n.location.start_line,n.slice]
  end
end
raise unless calls.map(&:first).tally=={attach_images:1,load_markdown_page:1,load_section:1,localize_ref_links:1,with_attachment:2}
rules={
  268=>["::Book",[271,:closed]],273=>["::Book",[271,:closed]],
  270=>["::Page?",[268,158,:delegated]],275=>["::Leaf",[273,158]],
  262=>["::Page?",[270,:closed]],276=>["::Page?",[272,:delegated,:closed]],
  277=>["::Hash[::String, ::Page?]",[270,363,:frame,:closed]],
  263=>["true | nil",[262,:update]],278=>["true | nil",[276,:update]],
  279=>["::String",[:capture,:closed]]
}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,calls:calls,rules:rules,
  assumptions:["closed private calls including fixture scope, no other entry, normal dispatch",
    "single press returns Leaf, delegated page optional, no user code rebinds or writes pages",
    "Page update! true or swallowed rollback nil, nil receiver raises, first mandatory capture String in gsub and literal filename"]}))
[nil,:closed,:delegated,:update,:frame,:capture].each do |cut|
  rows=slots.map(&:dup)
  rules.each do |i,(ty,deps)|
    next if deps.include?(cut) || deps.grep(Integer).any?{|j|rows[j-1].include?("untyped")}
    raise unless rows[i-1].sub!(/\tuntyped\n$/,"\t#{ty}\n")
  end
  File.write("#{out}/#{cut||'all'}.tsv",rows.join)
  groups=rows.drop(1).group_by{|r|r.split("\t").take(3)}
  p [cut,943-rows.grep(/untyped/).size,groups.values.map{|rs|rs.grep(/untyped/).size.then{|n|n==0 ? :full : n==rs.size ? :missing : :partial}}.tally]
end
__END__
e8b29470c36c472835b2805862e59aae6efb6c1ef04a7b8ac66d19a2c1c63756  app/models/demo_content.rb
d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329  app/models/book.rb
6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca  app/models/leaf.rb
4304815194c31461dd7c7380bcf0fe7f3277833ca2065d6e68b83971009e3cde  app/models/page.rb
