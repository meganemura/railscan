require "prism"
require "json"
require "digest"
proof,out=ARGV
data=JSON.parse(File.read(proof))
data["pins"].each{|p,h|raise p unless Digest::SHA256.file("#{out}/#{p}").hexdigest==h}
held=ENV.fetch("HOLD","").split(",")
deps=%w[closed_routes stable_mapping no_redispatch no_internal_entry path_precedence no_params_write stable_lookup no_engine_entry]
reads=data["rows"].select{|r|r["status"]=="required" && (held & (deps+Array(r["deps"])+[r["path"],r["key"]])).empty?}
other=[]
fallback=""
if ARGV[2]
  request=JSON.parse(File.read(ARGV[2]))
  raise unless request["data"]["pins"]==data["pins"] && request["held"].empty?
  keys=request["keys"]
  if ENV["SITE_INPUT"]=="1"
    safe=%w[blank? present? to_s if_node nil? inspect == !=]
    selected=request["data"]["rows"].select{|r|r[4] && safe.include?(r.last)}.to_h{|r|[[r.first,r[2]],r.last]}
    if ENV["ARG_INPUT"]=="1"
      request["data"]["rows"].select{|r|r[4] && r.last=="arguments_node"}.map(&:first).uniq.each do |path|
        Prism.parse_file("#{out}/#{path}").value.breadth_first_search do |n|
          if Prism::CallNode===n && %i[include? cast where].include?(n.name) && n.arguments
            n.arguments.arguments.each do |arg|
              next unless Prism::CallNode===arg && arg.name==:[] && arg.receiver&.slice=="params"
              pos={"line"=>arg.location.start_line,"column"=>arg.location.start_column}
              selected[[path,pos]]="argument:#{n.name}"
            end
          end
          false
        end
      end
    end
    data["rows"].each do |r|
      r["consumer"]=selected[[r["path"],r["pos"]]]
    end
  end
  other=data["rows"].select{|r|!reads.include?(r) && (keys.include?(":"+r["key"]) || r["consumer"]) && (held & (request["deps"]+[":"+r["key"]])).empty?}
  fallback=File.read("#{out}/sig/request.rbs")
  if ENV["SITE_INPUT"]=="1"
    fallback=fallback.sub(/: \(.*?\) -> request_value/,": (::Symbol) -> request_value")
  end
  raise unless fallback.include?("interface _RequestFields")
end
records=(reads+other).group_by{|r|r["path"]}.map do |path,rows|
  src=File.read("#{out}/#{path}")
  lines=rows.map do |r|
    pos=r["pos"]
    offset=src.lines.take(pos["line"]-1).sum(&:bytesize)+pos["column"]
    expr="params[:#{r["key"]}]"
    raise expr unless src.byteslice(offset,expr.bytesize)==expr
    [offset,"params","+::ActionController::Parameters",reads.include?(r) ? "::_PathInput" : "::_RequestFields"].join("\t")
  end
  [path,*lines].join("\n")+"\n\n"+src
end
File.write("#{out}/paths.tsv",records.join("\0"))
File.write("#{out}/sig/request.rbs",fallback+(reads.empty? ? "" : "interface _PathInput\n  def `[]`: (::Symbol) -> ::String\nend\n"))
File.write("#{out}/path-proof.json",JSON.pretty_generate({data:,reads:,other:,deps:,held:,verified:false}))
