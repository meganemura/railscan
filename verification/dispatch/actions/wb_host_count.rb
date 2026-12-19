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
hold << "host" unless ENV["EXPERIMENTAL_HOST"]=="1"
parent=JSON.parse(File.read(base+".json"))
raise unless parent["boot"]==boot && parent["hold"].sort==%w[arithmetic batch]
leaf=File.read(base+"/leaf.rbs")
mod=File.read(base+"/positionable.rbs")
raise unless leaf.include?("include ::Positionable")
cookie=Digest::SHA256.file(ARGV.fetch(4)).hexdigest
raise unless cookie=="df80220b37997fde49a3c2a6a7f54df3cbabd469ef5f3b960a2898c7b627086a"
pages=File.read(base+"/pages_controller.rbs")
unless hold.include?("cookie")
  raise unless pages.sub!(/def forget_reading_progress: .*$/){|s|s.sub("} -> untyped","} -> ::String?") or raise}
end
unless hold.include?("host")
  raise unless mod.sub!("moving: untyped","moving: ::Array[self | ::Leaf]")
  unless hold.include?("count")
    mod.sub!("  extend ::ActiveSupport::Concern", "  extend ::ActiveSupport::Concern\n  private def all_positioned_siblings: () -> (::Leaf::_SiblingCount & ::Leaf::ActiveRecord_Relation)")
    leaf << "\ninterface ::Leaf::_SiblingCount\n  def count: () -> ::Integer\nend\n"
    raise unless mod.sub!(/def position_as_percentage: .*$/){|s|s.sub("} -> untyped","} -> ::Float") or raise}
  end
end
[leaf,mod,pages].each{|s|RBS::Parser.parse_signature(s)}
FileUtils.cp_r(base,out)
File.write(out+"/pages_controller.rbs",pages)
File.write(out+"/leaf.rbs",leaf)
File.write(out+"/positionable.rbs",mod)
File.write(out+".json",JSON.pretty_generate({boot:,cookie:,hold:,verified:false,rename:false,
  parent:Digest::SHA256.file(base+".json").hexdigest,
  requires:["plain cookie jar delete returns missing nil or incoming string, no same-request nonstring writes","sole concrete host; stable lock block self and existing batch input","zero argument count on ungrouped sibling scope only, no default grouping or async","normal builtin numeric operations"],
  invalidate:"recompute on host, block, default scope or schema change; HOLD=host or count"}))
