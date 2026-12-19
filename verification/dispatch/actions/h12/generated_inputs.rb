require "json"
require "prism"
require "digest"
require "rbs"
base,out,report,manifest=ARGV
sites=JSON.parse(File.read(manifest))
db=JSON.parse(File.read("#{out}/db-proof.json"))["rows"]
held=ENV.fetch("HOLD","").split(",")
proof=[]
edits={}
records={}
JSON.parse(File.read(report))["files"].each do |f|
  path=f["path"]
  next unless path.start_with?("app/controllers/") && path.end_with?(".rb")
  src=File.read("#{out}/#{path}")
  raise unless Digest::SHA256.hexdigest(src)==sites["pins"].fetch(path)
  Prism.parse(src).value.breadth_first_search do |n|
    next false unless Prism::CallNode===n && n.name.to_s.match?(/\A\w+=\z/) && n.arguments&.arguments&.size==1
    arg=n.arguments.arguments.first
    next false unless arg.slice.match?(/\Aparams\[:\w+\](?:\[:\w+\])?\z/)
    pos={"line"=>arg.location.start_line,"column"=>arg.location.start_column}
    next false unless sites["rows"].any?{|row|row[0]==path && row[2]==pos && row[4]}
    start={"line"=>n.location.start_line,"column"=>n.location.start_column}
    c=f["calls"].find{|r|r["start"]==start && r["method_name"]==n.name.to_s}
    next false unless c && c["kind"]=="typed" && c["method_decls"]&.one?
    owner,attr=c["method_decls"].first.delete_prefix("::").delete_suffix("=").split("#")
    next false unless c["receiver_type"]=="(::#{owner} & ::#{owner}::_Unsaved)"
    row=db.find{|r|r["owner"]==owner && r["name"]==attr && r["active"] && %w[string text].include?(r["kind"])}
    next false unless row
    stem=owner.gsub(/([a-z])([A-Z])/,'\1_\2').downcase
    model="app/models/#{stem}.rb"
    raise unless Digest::SHA256.file("#{out}/#{model}").hexdigest==sites["pins"].fetch(model)
    next false if Prism.parse_file("#{out}/#{model}").value.breadth_first_search{|d|Prism::DefNode===d && d.name==n.name}
    file="sig/sigfactory/#{stem}.rbs"
    next false unless File.exist?("#{base}/#{file}")
    sig=edits[file]||=File.read("#{base}/#{file}")
    next false unless sig.match?(/^  def #{attr}=: \(::String\??\) -> ::String\??$/)
    deps=row["deps"]+%w[generated_writer no_override ordinary_attribute_set stable_unsaved standard_parser no_parameter_injection]+[owner,attr]
    active=(held&deps).empty?
    proof<<{path:,pos:,owner:,attr:,deps:,active:}
    next false unless active
    header="interface ::#{owner}::_Unsaved\n"
    raise unless sig.scan(header).one?
    sig.sub!(header,header+"  def #{attr}=: [V < ::request_value] (V) -> V\n")
    nested=arg.slice.include?("][:")
    next false if nested
    (records[path]||=[])<<[arg.location.start_offset,"params","+::ActionController::Parameters","::_RequestFields"].join("\t")
    false
  end
end
edits.each{|file,sig|RBS::Parser.parse_signature(sig);File.write("#{out}/#{file}",sig)}
File.write("#{out}/generated.tsv",records.map{|path,lines|[path,*lines].join("\n")+"\n\n"+File.read("#{out}/#{path}")}.join("\0"))
File.write("#{out}/generated-proof.json",JSON.pretty_generate({proof:,held:,verified:false}))
p proof.map{|r|r[:attr]}
