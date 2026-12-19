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
plans=[
 ["sections_controller","default_body","} -> untyped","} -> ::request_value",%w[request default]],
 ["leaf/searchable/class_methods","search","untyped terms","::request_value terms",%w[request search]],
 ["leaf/searchable/class_methods","sanitize_query_syntax","untyped terms","::request_value terms",%w[request search view]],
 ["leaf/searchable","matches_for_highlight","untyped terms","::request_value terms",%w[request view]],
 ["searches_helper","highlight_searched_content","untyped query","::request_value query",%w[request view]],
 ["forms_helper","auto_submit_form_with","**untyped attributes","**::Symbol attributes",%w[form]]]
edges=Hash.new { |h,k| h[k]=[] }
paths.grep(%r{^app/.*\.(rb|erb)$}).each do |path|
  if path.end_with?(".rb")
    tree=Prism.parse_file(root+"/"+path)
    raise unless tree.success?
    tree.value.breadth_first_search do |n|
      if Prism::CallNode===n && plans.any? { _1[1]==n.name.to_s }
        edges[n.name.to_s] << [path,n.message_loc.start_line]
      end
      false
    end
    next
  end
  File.foreach(root+"/"+path).with_index(1) do |line,no|
    plans.each do |_,name,*|
      next if name=="search" && !line.include?(".search(")
      next unless line.match?(/\b#{name}\b/) && !line.include?("def #{name}")
      edges[name] << [path,no]
    end
  end
end
raise edges.inspect unless edges.transform_values { _1.map(&:last).sort }==plans.map { _1[1] }.zip([[9],[8,9,16],[25,47],[21],[17,21],[1]]).to_h
FileUtils.cp_r(base,out)
decl="type request_value = ::String | ::Integer | ::Float | bool | nil | ::ActionController::Parameters | ::ActionDispatch::Http::UploadedFile | ::Array[::request_value]"
emitted=[]
plans.each do |file,name,old,type,keys|
  next if hold.intersect?(keys)
  path=out+"/"+file+".rbs"
  src=File.read(path)
  rows=src.lines.select { |line| line.include?("def #{name}:") && line.include?(old) }
  raise unless rows.one?
  updated=src.sub(rows.first){rows.first.sub(old,type)}
  RBS::Parser.parse_signature(updated)
  File.write(path,updated)
  emitted << name if keys.include?("request")
end
unless emitted.empty?
  RBS::Parser.parse_signature(decl)
  File.open(out+"/sections_controller.rbs","a"){ _1.puts "\n"+decl }
end
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,plans:plans,held:hold,
  requires:["standard JSON, query or multipart parsers, nested hashes converted to Parameters","no injected values or custom coercions",
    "closed reviewed templates and dispatch","form keyword method only, data absent"],
  invalidate:"parser, template, lookup, middleware or entry change",verified:false,rename:false}))
