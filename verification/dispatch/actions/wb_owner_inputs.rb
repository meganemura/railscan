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
hold=ENV.fetch("HOLD","").split(",")
hold |= ["access_token_scope"] unless ENV["TRY_OPTIONAL"]=="1"
owners={"Oauth::AccessToken"=>"access_token","Oauth::RefreshToken"=>"refresh_token"}
edges=[]
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:generate!
      recv=n.receiver&.slice
      owner=owners[recv]
      owner="access_token" if !recv && file=="app/models/oauth/access_token.rb"
      owner="refresh_token" if recv=="self.class" && file=="app/models/oauth/refresh_token/rotation.rb"
      if owner
        args=n.arguments.arguments
        raise unless args.one? && Prism::KeywordHashNode===args.first
        pairs=args.first.elements.to_h{|p|[p.key.unescaped,p.value]}
        edges<<[file,n.location.start_line,owner,["user","scope"].map{|k|pairs.fetch(k).type}]
      end
    end
    false
  end
end
p edges.map{|file,_,owner,_|[file.split("/").first,owner]}.tally
raise unless edges.count{|e|e.first.start_with?("app/")}==5
reports=ARGV.drop(4)
raise unless reports.size==2
proofs=reports.map do |path|
  files=JSON.parse(File.read(path)).fetch("files").to_h{|f|[f["path"],f]}
  edges.filter_map do |file,line,owner,_|
    next unless file.start_with?("app/")
    rows=files.fetch(file).fetch("calls").select{|c|c.dig("start","line")==line}
    %w[generate! user scope].map do |name|
      name="scope_without_admin" if name=="scope" && file=="app/models/oauth/access_token.rb"
      hits=rows.select{|r|r["method_name"]==name}
      raise unless hits.one? && hits.first["kind"]=="typed"
      hit=hits.first
      expected=case name
      when "generate!" then "::"+owners.key(owner)
      when "user" then "(::User | nil)"
      when "scope" then "::String"
      else "(::String | nil)"
      end
      raise unless hit["return_type"]==expected
      raise unless name!="generate!" || hit["method_decls"]==[expected+".generate!"]
      hit.values_at("start","end","method_decls","return_type")
    end
  end
end
raise unless proofs.first==proofs.last
FileUtils.cp_r(base,out)
owners.each_value do |owner|
  file=out+"/oauth/"+owner+".rbs"
  src=File.read(file)
  row=src.lines.find{|s|s.start_with?("  def self.generate!:")} or raise
  updated=row.dup
  unless hold.intersect?(["all",owner,"closed"]) || (owner=="refresh_token" && hold.include?("fixtures"))
    updated.sub!("user: untyped","user: ::User?") unless hold.include?("user")
    updated.sub!("scope: untyped","scope: "+(owner=="refresh_token" ? "::String" : "::String?")) unless hold.include?("scope") || hold.include?(owner+"_scope")
  end
  src.sub!(row,updated)
  RBS::Parser.parse_signature(src)
  File.write(file,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,spans:proofs.first,held:hold,
 requires:{closed:"fixed singleton, implicit and class receivers; no external or proxy calls",
 user:"association reader including nil",scope:"ordinary loaded non-null scope, optional transformed scope",
 fixtures:"fixture user and String scopes"},verified:false,rename:false}))
