require "prism"
require "digest"
require "json"
require "rbs"
dir=ARGV.fetch(0)
def source(gem,path,sha)
  src=File.read(File.join(Gem::Specification.find_by_name(gem,"8.1.4.1").full_gem_path,"lib",path+".rb"))
  raise path unless Digest::SHA256.hexdigest(src)==sha && Prism.parse(src).success?
  src
end
base=source("activesupport","active_support/testing/constant_lookup","f259576fc5bac3e573461f4e1b8ce3e699c8d2d2aba29986f588c6296566a701")
raise unless base.include?("break(constant) if yield(constant)") && base.match?(/ensure\s+names\.pop/)
def sites(n,scope=[],out=[])
  if Prism::ClassNode===n || Prism::ModuleNode===n
    scope=scope+[n.constant_path.slice]
  end
  if Prism::DefNode===n && n.slice.include?("determine_constant_from_test_name(name)")
    raise if n.receiver
    out<<["::"+scope.join("::"),n.name.to_s,n.slice.lines.map(&:strip)]
  end
  n.compact_child_nodes.each{|c|sites(c,scope,out)}
  out
end
inventory=[
 ["actionmailer","action_mailer","ccfbcd3626602b774f144c9271198e315f80f03e70284a1f16865c2d627bbefd"],
 ["actioncable","action_cable/connection","9967201f8c654e1b5774bbd1da8e160aef91213b280ffc47658132d45202cb4b"],
 ["actioncable","action_cable/channel","9f70e02c8eb70c4c6f29e68777c40fc3dc32d5937e2f4b1b7c0a7c349fa7aa1d"],
 ["actionview","action_view","a506b4608894bdbe92f18918191bc842ffe27f4564cd0d3a814bf3a8be74a94b"],
 ["actionpack","action_controller","34a203322af632d476a764e2d852033b44a2ab04338e85d6e93e7b7773f2d7e2"]
]
rows=inventory.map do |gem,path,sha|
  candidates=sites(Prism.parse(source(gem,path+"/test_case",sha)).value)
  raise path unless candidates.one?
  owner,name,lines=candidates.first
  raise name unless lines.shift=="def #{name}(name)" && lines.pop=="end"
  match=/\A(?:(\w+) = )?determine_constant_from_test_name\(name\) do \|constant\|\z/.match(lines.shift)
  var=match[1]
  expr=lines.shift
  guard=case expr
  when /\AClass === constant && constant < [\w:]+\z/ then "Class"
  when "Module === constant && !(Class === constant)" then "Module"
  else raise expr
  end
  raise name unless lines.shift=="end"
  if var
    raise name unless lines.size==2 && lines.last==var && lines.first.match?(/\Araise \w+\.new\(name\) if #{var}\.nil\?\z/)
  else
    raise name unless lines.empty?
  end
  {owner:,name:,guard:,raises:!!var}
end
File.write("#{dir}/lookup.json",JSON.generate(rows))
parents=rows.flat_map do |r|
  parts=r[:owner].delete_prefix("::").split("::")
  (1...parts.size).map do |n|
    kind=parts[n-1]=="TestCase" ? "class" : "module"
    "#{kind} ::#{parts.take(n).join("::")}\nend\n"
  end
end
File.write("#{dir}/lookup_parents.rbs",parents.uniq.join)
