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
pins=ARGV.drop(4).map{|f| Digest::SHA256.file(f).hexdigest}
models=JSON.parse(File.read(full+"/facts.json")).fetch("models")
owners=models.flat_map do |model|
  model.fetch("associations").filter_map do |a|
    [model["name"],a["name"]] if a["model"]=="ActiveStorage::Attachment"
  end
end.sort
raise unless owners.map(&:first).uniq==%w[ActionText::Markdown ActiveStorage::Blob ActiveStorage::VariantRecord Book Picture]
raise unless pins==%w[fc47674736372780abd2a4dc0d84bef242f5ca156a457cd7fa6308291e397fcf 994409804fae70833c2be8580932662385f98ce9c10f85e58314503d8a0674b1]
lock=File.read(root+"/Gemfile.lock")
raise unless lock.include?("turbo-rails (2.0.11)") && lock.include?("439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7")
raise unless File.read(base+"/leafable.rbs").match?(/def owning_book: .* -> \(::Book \| nil\)$/)
rules=[
 ["action_text/markdown/uploads_controller","set_attachment","::Book?",%w[attachment record owners]],
 ["leafables_controller","broadcast_being_edited_indicator","(::ActiveJob::Base | false)",%w[broadcast enqueue]]]
FileUtils.cp_r(base,out)
rules.each do |file,name,type,deps|
  next if hold.intersect?(deps)
  path=out+"/"+file+".rbs"
  rbs=File.read(path)
  raise unless rbs.sub!(/def #{name}: .*$/){|s| s.sub("} -> untyped","} -> #{type}") or raise}
  RBS::Parser.parse_signature(rbs)
  File.write(path,rbs)
end
File.write(out+".json",JSON.pretty_generate({boot:,owners:,pins:,rules:,hold:,verified:false,rename:false,
  requires:["normal single attachment lookup; both optional sends nil or reviewed owning_book on persisted polymorphic domain","stock Turbo broadcast job and ActiveJob enqueue dispatch; no return override"],
  unknown:"enqueue success does not establish future delivery; external persisted record types require recheck",
  invalidate:"recompute on boot, source, persisted owner, gem, callback or queue contract changes; HOLD individual inputs"}))
