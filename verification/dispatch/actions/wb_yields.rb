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
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","app")
files=IO.popen(["git","-C",root,"ls-files","-z","--","app"], &:read).split("\0")
calls=Hash.new { |h,k| h[k]=[] }
files.grep(/\.(rb|jbuilder)$/).each do |file|
  tree=Prism.parse_file(File.join(root,file))
  raise file unless tree.success?
  stack=[tree.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n
    calls[n.name] << [file,n.message_loc.start_line] if %i[role_for localize_ref_links load_markdown_page].include?(n.name)
  end
end
raise calls.inspect unless calls[:role_for]==[["app/views/books/_form.json.jbuilder",12]] &&
  calls[:localize_ref_links]==[["app/models/demo_content.rb",31]] &&
  calls[:load_markdown_page]==[["app/models/demo_content.rb",25]]
ledger={
  view:{sites:calls[:role_for],via:["new/edit before_action set_users:85","User.active.ordered",
    "new/edit json partial","Jbuilder collection yields one model","Book::Accessable#role_for"],
    requires:["only reviewed partial entries","no collection replacement","User scopes preserve element"]},
  page:{sites:calls.values_at(:load_markdown_page,:localize_ref_links).flatten(1),
    via:["Book#press:15 creates Leaf with supplied Page","normal indexed store requires Page: nil cannot return from leaf; nil Leaf cannot return from slug",
         "Leaf#slug:14 parameterize or string fallback","local hash indexed writes:27","first input held: scope alone cannot rule out missing target"],
    requires:["normal Page or nil getter and standard nil dispatch","slug always returns String on normal exit","closed local hash writes"]}
}
FileUtils.cp_r(base,out)
[
 [:view,"book/accessable","role_for","untyped user","::User user"],
 [:page,"demo_content","self.localize_ref_links","untyped pages","::Hash[::String, ::Page] pages"]
].each do |key,file,name,old,new_type|
  path=out+"/"+file+".rbs"
  src=File.read(path)
  rows=src.lines.select { |l| l.include?("def #{name}:") }
  raise unless rows.one? && rows.first.include?(old)
  next if hold.include?(key.to_s)
  updated=src.sub(rows.first){rows.first.sub(old,new_type)}
  RBS::Parser.parse_signature(updated)
  File.write(path,updated)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,routes:ledger,held:hold,
  assumes:"fixed reviewed sources and normal lookup, no external entries",
  withdraw:"on route, template, scope, lookup, callback, schema or effect change recheck dependent group",
  verified:false,rename:false}))
