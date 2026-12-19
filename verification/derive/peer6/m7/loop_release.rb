require "json"
require "digest"
require "rbs"
dir=ARGV.fetch(0)
sites=JSON.load_file("#{dir}/lookup.json")
base=File.read("#{dir}/lookup.rbs")
raise unless Digest::SHA256.hexdigest(base)=="5f4af4cc2743c5ed5cb132a63b6f5968c2adaa0aa61de18e1e71706e35fcf887"
if ARGV[1]=="read"
  7.times do |i|
    text=File.read("#{dir}/live#{i}.rbs")
    expected=base.lines.each_slice(3).with_index.reject{|_,j|i==j || i==6}.map(&:first).join
    raise i.to_s unless text==expected
    RBS::Parser.parse_signature(text)
  end
  exit
end
require_relative "loop_runtime"
hashes=%w[ccfbcd3626602b774f144c9271198e315f80f03e70284a1f16865c2d627bbefd
9967201f8c654e1b5774bbd1da8e160aef91213b280ffc47658132d45202cb4b
9f70e02c8eb70c4c6f29e68777c40fc3dc32d5937e2f4b1b7c0a7c349fa7aa1d
a506b4608894bdbe92f18918191bc842ffe27f4564cd0d3a814bf3a8be74a94b
34a203322af632d476a764e2d852033b44a2ab04338e85d6e93e7b7773f2d7e2]
raise unless sites.size==5
claims=sites.map.with_index do |site,i|
  receiver=site.fetch("owner").delete_suffix("::Behavior::ClassMethods")
  klass=Object.const_get(receiver)
  nestedName="determine_constant_from_test_name"
  expected={receiver:,owner:site["owner"],name:site["name"],nestedOwner:"::ActiveSupport::Testing::ConstantLookup::ClassMethods",
    outerLine:[68,175,227,213,409].fetch(i),innerLine:36,nestedName:,outerSha:hashes.fetch(i),innerSha:"f259576fc5bac3e573461f4e1b8ce3e699c8d2d2aba29986f588c6296566a701"}
  outer=klass.public_method(site.fetch("name"))
  inner=klass.method(nestedName)
  raise unless outer.arity==1 && inner.arity==1
  observed={receiver:"::#{klass.name}",owner:"::#{outer.owner.name}",name:outer.original_name.to_s,
    nestedOwner:"::#{inner.owner.name}",nestedName:inner.original_name.to_s,
    outerLine:outer.source_location.last,innerLine:inner.source_location.last,outerSha:Digest::SHA256.file(outer.source_location.first).hexdigest,
    innerSha:Digest::SHA256.file(inner.source_location.first).hexdigest}
  {site:,expected:,observed:}
end
File.write("#{dir}/claims.json",JSON.generate(claims))
