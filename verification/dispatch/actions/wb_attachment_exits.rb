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
files=ARGV.drop(4).sort
pins=files.map{|p|[File.basename(p),Digest::SHA256.file(p).hexdigest]}
digest=Digest::SHA256.hexdigest(files.map{|p|"#{Digest::SHA256.file(p).hexdigest}  #{p}\n"}.join)
raise unless digest=="f0ee1801b0aec36609f455f7a3c919082a68f035a4c3208eb761457cd719dc4c"
raise unless File.read(root+"/Gemfile.lock").include?("439aad5ac9b0af1c24ef0aa0ff05b0d07c9da9a7")
raise unless File.read(base+"/book.rbs").include?("def cover_attachment=: (::ActiveStorage::Attachment?)")
raise unless File.read(base+"/picture.rbs").include?("def image_attachment: () -> ::ActiveStorage::Attachment?")
rules=[
 ["books_controller","remove_cover","nil",%w[one purge writer]],
 ["picture","large_image","(::ActiveStorage::Attached::One | ::ActiveStorage::Variant | ::ActiveStorage::VariantWithRecord | nil)",%w[one variant]]]
FileUtils.cp_r(base,out)
rules.each do |file,name,type,deps|
  next if hold.intersect?(deps)
  path=out+"/"+file+".rbs"
  rbs=File.read(path)
  raise unless rbs.sub!(/^  (private )?def #{name}: .*$/){|s|s.sub("} -> untyped","} -> #{type}") or raise}
  RBS::Parser.parse_signature(rbs)
  File.write(path,rbs)
  next unless name=="large_image"
  support=files.filter_map do |p|
    next unless File.basename(p).match?(/\A(one|variant|variant_with_record)1164.rb/)
    tree=Prism.parse_file(p)
    raise unless tree.success?
    cls=tree.value.breadth_first_search{|n|Prism::ClassNode===n}
    prefix=cls.constant_path.slice.start_with?("ActiveStorage::") ? "" : "ActiveStorage::"
    parent=cls.superclass ? " < ::ActiveStorage::#{cls.superclass.slice}" : ""
    "class ::#{prefix}#{cls.constant_path.slice}#{parent}\nend\n"
  end.join
  RBS::Parser.parse_signature(support)
  File.write(out+"/storage_support.rbs",support)
end
File.write(out+".json",JSON.pretty_generate({boot:,pins:,rules:,hold:,verified:false,rename:false,
  requires:["stable generated single attachment proxy","purge reset calls ordinary has_one nil writer; no overriding setter","allow_nil delegate may lose target; normal variant dispatch tracks either configuration"],
  invalidate:"recheck lock, association, boot, proxy and setter owner on change; HOLD one, purge, writer or variant"}))
