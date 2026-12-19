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
peer="tmp/peer1685.tsv"
raise unless Digest::SHA256.file(peer).hexdigest=="539f83ab45e9d47461fa6eaad148b79603707ba6805d693976173874d4bf529f"
row=File.readlines(peer,chomp:true).map { |s| s.split("\t") }.find { |r| r[4]=="B5a2a7c3a2f0c" }
raise unless row[6]=="::User?"
outer=:accessable_or_published
inner=row[2].to_sym
sites=[]
defs=[]
paths.each do |path|
  next unless File.read(root+"/"+path).include?(outer.to_s)
  raise unless path.end_with?(".rb")
  tree=Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && [outer,inner].include?(n.name)
      raise if n.arguments || n.block
      raise unless n.receiver&.slice==(n.name==outer ? "Book" : nil)
      sites<<[path,n.location.start_line,n.name]
    elsif Prism::DefNode===n && [outer,inner].include?(n.name)
      raise unless n.parameters.slice=="user: Current.user"
      defs<<n.name
    end
    false
  end
end
raise unless defs.sort==[outer,inner] && sites.map(&:last).tally=={outer=>6,inner=>1}
raise unless sites.select{|s|s.last==inner}==[["app/models/book/accessable.rb",12,inner]]
stable=ENV["STABLE"]=="1"
file="/book/accessable/class_methods.rbs"
src=File.read(base+file)
type=stable ? "::User" : row[6]
if hold.empty?
  raise unless src.sub!("def #{inner}: (?user: untyped)", "def #{inner}: (?user: #{type})")
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+file,src)
File.write(out+".json",JSON.pretty_generate(boot:boot,peer:row,sites:sites,held:hold,stable:stable,
  requires:["closed omitted arguments, standard Current.user is User or nil on each read",
    "stable lookup, no dynamic entries or overrides"]+(stable ? ["standard present?, same context and user binding across guard and inner default"] : []),
  verified:false,rename:false))
