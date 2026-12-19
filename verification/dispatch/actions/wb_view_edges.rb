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
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
views=JSON.parse(File.read(full+"/facts.json")).fetch("views")
hold=ENV.fetch("HOLD","").split(",")
manifest={}
sites=[]
names=/\b(link_to_(?:previous|next)_leafable|hotkey_data_attributes|arrangement_actions|sanitize_content)\b/
paths.grep(/^app\//).each do |path|
  file=root+"/"+path
  manifest[path]=Digest::SHA256.file(file).hexdigest
  File.foreach(file).with_index(1){|line,i| sites << [path,i,$1] if line =~ names}
end
entries=sites.select{|path,i,n| n.start_with?("link_to_") && path.end_with?(".erb")}
raise unless entries.size==4 && entries.all?{|path,i,n|
  line=File.readlines(root+"/"+path)[i-1]
  line.match?(/<%=\s*#{n}\(leaf(?:, hotkey: false, for_edit: true)?\)\s*%>/)
}
raise unless sites.count{|_,_,n| n.start_with?("link_to_")}==6
raise unless sites.select{|_,_,n|n=="hotkey_data_attributes"}.map{|p,i,_|[p,i]}==
  [31,42,46,55,59,66].map{|i|["app/helpers/books_helper.rb",i]}
edges=[]
writes={}
def edit(lines,name)
  ids=lines.each_index.select{|i| lines[i].match?(/^  (private )?def #{name}: /)}
  raise name unless ids.one?
  lines[ids.first]=yield lines[ids.first]
end
[["BooksHelper","books","ArrangementHelper","arrangement","arrangement_actions",10,"::String"],
 ["SearchesHelper","searches","PagesHelper","pages","sanitize_content",24,"::String?"]].each do |caller,file,target,origin,name,line,type|
  matching=views.select{|v|v["helpers"].include?(caller)}
  raise unless matching.size==30 && matching.all?{|v|
    v["helpers"].count(target)==1 && v["helper_methods"].none?{|m|m["name"]==name}}
  raise unless sites.include?(["app/helpers/#{file}_helper.rb",line,name])
  source=File.readlines(base+"/#{origin}_helper.rbs").grep(/^  def #{name}: /)
  raise unless source.one? && source.first.end_with?(" -> #{type}\n")
  edges << {caller:,target:,name:,line:,source:,contexts:matching.map{|v|v["owner"]}}
  lines=File.readlines(base+"/#{file}_helper.rbs")
  unless hold.include?("view")
    edit(lines,name) do |s|
      raise unless s.end_with?(" -> untyped\n") && lines.index(s)>lines.index("interface ::#{caller}::_View\n")
      s.sub(/untyped$/,type)
    end
  end
  writes[file]=lines
end
books=writes.fetch("books")
unless hold.include?("entries")
  %w[link_to_previous_leafable link_to_next_leafable].each do |name|
    edit(books,name){|s| s.gsub(/(\?(?:hotkey|for_edit): )untyped/,'\1bool')}
  end
end
edit(books,"hotkey_data_attributes") do |s|
  s=s.sub("untyped key","::String key") unless hold.include?("private")
  s=s.sub("enabled: untyped","enabled: bool") if (hold & %w[entries private]).empty?
  s.sub(/untyped$/,"::Hash[::Symbol, ::String]?")
end
raise if File.exist?(out+".json")
FileUtils.cp_r(base,out)
writes.each do |file,lines|
  RBS::Parser.parse_signature(lines.join)
  File.write(out+"/#{file}_helper.rbs",lines.join)
end
File.write(out+".json",JSON.pretty_generate({boot:,manifest:,sites:,edges:,hold:,
  assumptions:["frozen ordered helper chains with no shadowing, helper-only view context",
    "closed direct ERB calls with boolean defaults or literals",
    "five private calls with literal string and optional forwarded flag",
    "guard false returns nil, true returns symbol keys and string values"],
  verified:false,rename:false}))
