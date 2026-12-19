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
manifest={}
sites=[]
refs=[]
names=%i[web_share_button qr_code_image button_to_copy_to_clipboard]
paths.each do |file|
  src=File.binread(root+"/"+file)
  manifest[file]=Digest::SHA256.hexdigest(src)
  if file.end_with?(".rb")
    tree=Prism.parse(src)
    raise file unless tree.success?
    tree.value.breadth_first_search do |n|
      if Prism::CallNode === n
        raise file if names.include?(n.name)
        refs << [file,n.location.start_line,n.name] if n.receiver&.slice=="QrCodeLink"
      end
      false
    end
    next
  end
  next unless names.any? { src.include?(_1.to_s) }
  src.lines.each_with_index do |line,i|
    next unless names.any? { line.include?(_1.to_s) }
    code=line.strip.delete_prefix("<%=").delete_suffix("%>").strip.delete_suffix(" do")
    tree=Prism.parse(code)
    call=tree.value.statements.body.first
    raise file unless tree.success? && tree.value.statements.body.one? && Prism::CallNode === call && names.include?(call.name) && !call.receiver
    args=call.arguments.arguments
    raise unless args.size==(call.name==:web_share_button ? 3 : 1) && args.drop(1).all? { Prism::StringNode === _1 }
    local=args.first.slice
    if local=="@api_token.raw_token"
      raise unless call.name==:button_to_copy_to_clipboard
      route="raw_token"
    else
      raise unless %w[url public_url].include?(local)
      bindings=src.lines.take(i).grep(/\b#{local}\s*=(?!=)/)
      raise unless bindings.one?
      route=bindings.first[/\b#{local}\s*=\s*(\w+_url)\(/,1] or raise
    end
    sites << [file,i+1,call.name,route]
  end
end
raise sites.size.to_s unless sites.map { _1[2] }.tally=={web_share_button:3,qr_code_image:3,button_to_copy_to_clipboard:4}
raise refs.inspect unless refs.map(&:last).tally=={new:2,from_signed:2}
blocked=ENV.fetch("REVOKE","").split
inputs={}
read=lambda do |name|
  src=File.read("#{base}/#{name}.rbs")
  inputs[name]=Digest::SHA256.hexdigest(src)
  src
end
routes=read.call("_route_helpers")
sites.map(&:last).uniq.each do |route|
  next if route=="raw_token"
  blocked << route unless routes.lines.grep(/^  def #{route}: /).map { _1.chomp.split(" -> ").last }==["::String"]
end
blocked << "raw_token" unless read.call("api_token").include?("def raw_token: () ?{ (?) -> untyped } -> ::String?")
blocked << "payload" unless ENV["HISTORY"]
FileUtils.cp_r(base,out)
ledger=[]
helpers=read.call("invitations_helper")
names.each do |name|
  row=helpers.lines.find { _1.start_with?("  def #{name}:") } or raise
  deps=sites.select { _1[2]==name }.map(&:last).uniq+%w[closed templates]
  edited=row.dup
  edited.sub!("untyped url",name==:button_to_copy_to_clipboard ? "::String? url" : "::String url") if (deps & blocked).empty?
  if name==:web_share_button && (blocked & %w[closed templates]).empty?
    edited.sub!("untyped title","::String title")
    edited.sub!("untyped text","::String text")
  end
  helpers.sub!(row,edited)
  ledger << [name,deps,edited.strip]
end
qr=read.call("qr_code_link")
blocked << "segment" unless qr.include?("def signed: () ?{ (?) -> untyped } -> ::String")
qr.sub!("untyped signed","::String signed") if (blocked & %w[closed segment]).empty?
history=sites.select { _1[2]==:qr_code_image }.map(&:last)+%w[closed templates payload]
if (history & blocked).empty?
  qr.sub!("untyped url","::String url")
  qr.sub!(/(def url: .* -> )untyped$/) { $1+"::String" }
end
{"qr_code_link"=>qr,"invitations_helper"=>helpers}.each do |name,src|
  RBS::Parser.parse_signature(src)
  File.write("#{out}/#{name}.rbs",src)
end
File.write(out+".json",JSON.pretty_generate({boot:,manifest:,inputs:,sites:,refs:,ledger:,blocked:,history:,verified:false,rename:false,
 assumes:["frozen view scopes and helper dispatch, no untracked aliases, rebinding, external or reflective calls",
 "route segment id String unmodified, test signed reader String",
 "payload arm only: all historical verified payloads String, no later ivar mutation"]}))
p blocked
