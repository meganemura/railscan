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
sites=Hash.new { |h,k| h[k]=[] }
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise unless tree.success?
  tree.value.breadth_first_search do |node|
    if Prism::CallNode===node && (%i[uploaded_file? uploaded_files_only].include?(node.name) ||
        (node.name==:create! && node.receiver&.slice=="FirstRun"))
      arg=node.arguments.arguments.first
      shape=if Prism::HashNode===arg
        raise unless arg.elements.all? { |e| Prism::AssocNode===e && Prism::StringNode===e.value && Prism::SymbolNode===e.key }
        arg.elements.map { _1.key.unescaped }.sort
      else
        arg.name
      end
      sites[node.name]<<[file,node.message_loc.start_line,shape]
    end
    false
  end
end
raise sites.inspect unless sites.transform_values { |v| v.map { _1.drop(1) }.sort }==
  {uploaded_file?:[[13,:value],[45,:[]]],uploaded_files_only:[[8,:permit],[99,:permit]],create!:[[11,:user_params],[51,%w[email_address name password]],[59,%w[email_address name password]]]}
decl=File.readlines(base+"/sections_controller.rbs").grep(/^type request_value =/)
raise unless decl.one? && decl.first.include?("::ActionDispatch::Http::UploadedFile")
raise unless File.read(base+"/first_runs_controller.rbs").match?(/def user_params: .* -> ::ActionController::Parameters$/)
plans=[
 ["uploaded_files","uploaded_file?","value","::request_value",%w[request raw filtered]],
 ["first_run","self.create!","user_params","(::ActionController::Parameters | { email_address: ::String, name: ::String, password: ::String })",%w[request permit]]]
FileUtils.cp_r(base,out)
plans.each do |file,name,arg,type,keys|
  next if hold.intersect?(keys)
  path=out+"/"+file+".rbs"
  src=File.read(path)
  old="def #{name}: (untyped #{arg})"
  raise unless src.scan(old).one? && src.sub!(old,old.sub("untyped",type))
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,sites:sites,decl:decl,plans:plans,held:hold,
  assumes:{request:"closed app callers, standard request parsers and no injected values",
    raw:"direct request indexing including missing keys",filtered:"permit preserves scalar values, reject yields each pair",
    permit:"normal user_params returns Parameters unchanged or two test record callers"},
  invalidate:"recheck affected path on entry, alias, parser, block or lookup changes",verified:false,rename:false}))
