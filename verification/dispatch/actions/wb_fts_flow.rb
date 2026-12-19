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
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","db/schema.rb")
schema=File.read(root+"/db/schema.rb")
raise unless schema.include?('"leaf_search_index", "fts5"')
rules={
 with_search_results_for:["guard","terms","::String",[26,48]],
 unique_matching_terms:["pick","content","::String",[52]],
 execute_sql_with_binds:["bind","statement","(::String | ::Integer | nil)",[77,83,91]]}
sites=Hash.new { |h,k| h[k]=[] }
paths.grep(%r{^app/.*\.rb$}).each do |file|
  ast=Prism.parse_file(File.join(root,file))
  raise file unless ast.success?
  stack=[ast.value]
  until stack.empty?
    n=stack.pop
    stack.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && rules.key?(n.name)
    raise unless file=="app/models/leaf/searchable.rb"
    args=n.arguments.arguments.map { |arg| Prism::StringNode===arg ? :literal : arg.name }
    sites[n.name] << [n.message_loc.start_line,args]
  end
end
raise unless sites[:execute_sql_with_binds].sort.map(&:last)==[
 %i[literal id sanitize_for_index sanitize_for_index],%i[literal sanitize_for_index sanitize_for_index id],%i[literal id]]
FileUtils.cp_r(base,out)
rules.each do |name,(key,param,type,lines)|
  raise unless sites[name].map(&:first).sort==lines
  path=out+"/leaf/searchable"+(key=="guard" ? "/class_methods" : "")+".rbs"
  src=File.read(path)
  raise if key=="guard" && !src.match?(/def sanitize_query_syntax: .* -> ::String\?$/)
  raise if key=="bind" && !src.match?(/def sanitize_for_index: .* -> ::String\?$/)
  next if hold.include?(key)
  old="def #{name}: ("+(key=="bind" ? "*" : "")+"untyped #{param})"
  raise unless src.sub!(old,old.sub("untyped",type))
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,schema:Digest::SHA256.hexdigest(schema),
  sites:sites,rules:rules,held:hold,requires:["closed reviewed app entries","normal lookup, unchanged locals"],
  guard:"truthy sanitized String?",pick:"single SQLite FTS5 highlight projection with standard text cast after truthy guard",
  bind:"literal and nullable integer id and nullable sanitized strings, element bound only",
  invalidate:"recheck affected branch on lookup, entry, adapter, projection or schema change",verified:false,rename:false}))
