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
sites=paths.flat_map do |f|
  File.readlines(root+"/"+f).each_with_index.filter_map do |line,i|
    [f,i+1] if line.match?(/\bformat_code\b|\bformatted_(user|approval)_code\b/)
  end
end
model="app/models/oauth/device_grant.rb"
raise unless sites.select { |f,line| f==model }.map(&:last)==[57,105,106,109,110]
file="/oauth/device_grant.rbs"
src=File.read(base+file)
signature="  def self.format_code: (untyped code) ?{ (?) -> untyped } -> ::String"
raise unless src.lines.count { |l| l.chomp==signature }==1
raise unless src.include?("def raw_approval_code: () ?{ (?) -> untyped } -> ::String?")
routes={
  column:"generated and saved or full finder, normal exits only, no subsequent dirty alias writes including callbacks",
  accessor:"standard attr_accessor, initial nil or generated String, only pinned writer",
  entry:"closed active call sites and templates, no dynamic extra callers or dispatch overrides",
  nil_exit:"standard nil has no range slice; first send raises before interpolation returns"
}
held=ENV["HOLD"]
FileUtils.cp_r(base,out)
unless held
  replacement=signature.sub("untyped code","::String code")
  replacement+="\n                  | (nil code) ?{ (?) -> untyped } -> bot" unless ENV["STABLE"]
  src.sub!(signature,replacement)
  if ENV["STABLE"]
    routes[:stable]="ordinary accessor, no writer or alias effect between adjacent reads, no concurrent mutation"
    raise unless src.sub!("  def raw_approval_code: ", "  %a{pure} def raw_approval_code: ")
  end
  RBS::Parser.parse_signature(src)
  File.write(out+file,src)
end
File.write(out+".json",JSON.pretty_generate(boot:boot,sites:sites,routes:routes,held:held,
  stable:ENV["STABLE"],base:Digest::SHA256.file(base+file).hexdigest,verified:false,rename:false))
