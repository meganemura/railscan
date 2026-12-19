require "prism"
require "rbs"
require "json"
require "digest"
require "fileutils"
root,rails,base,out=ARGV
raise if File.exist?(out)
pins={
  root+"/app/models/user.rb"=>"32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3",
  root+"/app/models/leaf/editable.rb"=>"f4a1589e01e4eca54021c987a2d6801139aa61159fa5b07fb79861c91aa3e371",
  rails+"/transaction.rb"=>"6db35a521f503b95fc94e739142e4148badd9fa6e7b853e3f6ed64a97fdd3be7",
  rails+"/database_statements.rb"=>"a44aae8031d54020cf3f5414d7f95357e7c8e02b5e3efd5486fdfe7a2327f377",
  rails+"/transactions.rb"=>"554f7c061e14b7c38b95395a9d96bd210023355019bea1e91d88cc309354684e"}
pins.each{|p,h|raise p unless Digest::SHA256.file(p).hexdigest==h}
writers=JSON.parse(File.read(base+".writers.json"))
raise unless writers["hold"].empty?
hold=ENV.fetch("HOLD","").split(",")
FileUtils.cp_r(base,out)
FileUtils.cp(base+".json",out+".json")
ledger={}
def narrow(out,stem,name)
  path=out+"/"+stem+".rbs"
  src=File.read(path)
  raise name unless src.sub!(/^(  (?:private )?def #{name}: .* -> )bool\?$/){$1+"true?"}
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
%w[user leaf/editable].each do |stem|
  owner=stem.split("/").first.capitalize
  ast=Prism.parse_file(root+"/app/models/"+stem+".rb")
  raise unless ast.success?
  methods=owner=="User" ? %w[deactivate] : %w[update_and_record_edit update_without_recording_edit]
  methods.each do |name|
    fn=ast.value.breadth_first_search{|n|Prism::DefNode===n && n.name.to_s==name}
    tx=fn.body.body.last
    raise unless tx.name==:transaction && !tx.receiver && Prism::BlockNode===tx.block
    tail=tx.block.body.body.last
    raise unless tail.name==:update! && !tail.receiver && !tail.block
    writer=writers["rows"].fetch(owner)
    raise unless writer["result"]=="true?"
    deps=writer["deps"]+[name,"block_return","no_nonlocal_exit"]
    ledger[name]={line:tail.location.start_line,deps:deps}
    narrow(out,stem,name) unless deps.intersect?(hold)
  end
  next unless owner=="Leaf"
  branch=ast.value.breadth_first_search{|n|Prism::DefNode===n && n.name==:edit}.body.body.last
  raise unless [branch.statements,branch.subsequent.statements].map{|s|s.body.last.name.to_s}==methods
  deps=methods.flat_map{|m|ledger[m][:deps]}.uniq+["edit","host"]
  ledger["edit"]={deps:deps}
  [stem,"leaf"].each{|s|narrow(out,s,"edit")} unless deps.intersect?(hold)
end
raise unless (hold-ledger.values.flat_map{|r|r[:deps]}).empty?
sha=Dir.chdir(out){Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+Digest::SHA256.file(p).hexdigest}.join)}
File.write(out+".tails.json",JSON.pretty_generate({pins:pins,sha:sha,ledger:ledger,hold:hold,
  assumes:["ordinary save!, transaction and lock return semantics","no alternate receiver or callback exit"],
  exceptional:"invalid input may raise; retain writer input diagnostics",verified:false,rename:false}))
p [sha,ledger.keys.reject{|m|ledger[m][:deps].intersect?(hold)}]
