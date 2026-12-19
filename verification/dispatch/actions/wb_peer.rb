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
raw=File.binread(ENV.fetch("PEER"))
sha=Digest::SHA256.hexdigest(raw)
raise unless sha=="0696b738b69278471f8b5b4e89e3b9bffbc934a17f27c00f2a1bc9bf70594e96"
peer=JSON.parse(raw)
raise unless peer["boot"]==boot && peer["rows"].size==8
FileUtils.cp_r(base,out)
changes=[]
peer["rows"].each do |row|
  owner,kind,name=row.fetch("key")
  raise unless row["boot"]==boot && row["origin"]["assumes"]
  stem=owner.gsub("::","/").gsub(/([a-z])([A-Z])/,'\1_\2').downcase
  path=out+"/"+stem+".rbs"
  src=File.read(path)
  prefix="def #{kind=="singleton" ? "self." : ""}#{name}: "
  lines=src.lines.select { |l| l.include?(prefix) }
  raise unless lines.one?
  current=lines.first.split(prefix).last.chomp
  before,after=row.values_at("before","after")
  case name
  when "create!"
    raise unless current==after
    next
  when "all_but_port"
    after=after.sub(/ -> ::Array\[::String\?\]$/, " -> ::Array[untyped]")
    raise unless after.end_with?(" -> ::Array[untyped]")
  when "with_attachment"
    before=before.sub("untyped filename","::String? filename")
    after=after.sub("[Input, Result]","[Result]").gsub("Input","::String?")
  when "revoke_access","revoke_families"
    result=current.split(" -> ").last
    raise unless %w[::Integer ::Integer?].include?(result)
    before=before.sub(/untyped$/,result)
    after=after.sub(/untyped$/,result)
  when "authorization_request_params"
    raise unless File.read(base+"/oauth/authorizations_controller.rbs").match?(/def authorization_request_params: .* -> ::ActiveSupport::HashWithIndifferentAccess$/)
  end
  raise [current,before].inspect unless current==before
  held=hold.intersect?(["all",name]) || (name=="insert_at_default_position" && hold.include?("with_positioning_lock"))
  changes << {key:row["key"],current:current,after:after,held:held,requires:row["origin"]["assumes"]}
  next if held
  updated=src.sub(lines.first){lines.first.sub(current){after}}
  RBS::Parser.parse_signature(updated)
  File.write(path,updated)
end
File.write(out+".json",JSON.pretty_generate({boot:boot,peer:sha,changes:changes,
  invalidate:"recheck peer rows on source, callback, host, schema, lookup or input change",verified:false,rename:false}))
