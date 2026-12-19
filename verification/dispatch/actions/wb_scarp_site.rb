require_relative "wb_decoder_boundary"
WITH_DATES=DecoderBoundary.check!
# Offline instrumented copy only. Rebuild separately for each withdrawn premise.
require "digest"
require "json"
copy,run,ledger=ARGV
sha=->(file){Digest::SHA256.file(file).hexdigest}
raise unless sha[ledger]=="6f5790cf4f993b0ea2c9cbd1f292a6ca0284e64c9a3507d318e250d020bd4afd"
e=JSON.parse(File.read(ledger))
path=e.fetch("path")
src=File.join(run,path)
raise unless sha[File.join(run,"sources.json")]=="da49fd6f24de1d6f2c766e7fdb65b6cf92017c93e213cccb3197678951a9d0b7"
JSON.parse(File.read(File.join(run,"sources.json"))).each do |p,digest|
  raise p unless sha[File.join(run,p)]==digest
end
sig=Dir.chdir(File.join(run,"sig")) do
  Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+sha[p]}.join)
end
if WITH_DATES
  if ENV["PAIR"]=="1"
    raise unless sig=="aa72b4e33a49347465cf35dc0a72c2cb2ccd506f5e133d21243a7d9911b326f0"
  else
  raise unless sig=="893c49de1743df78086f25f776d1b2d778bee940f43fae3be809781f66e6df89"
  end
else
raise unless sig=="a397cf82b149bb18a2fc1e136896cd734e14f38442584ddca533e76fc47d444b"
end
raise unless sha[src]==e["sha"]
hold=ENV.fetch("HOLD","").split(",")
raise unless (hold-%w[decoder closed kernel mutation iteration 171 177 191]).empty?
lines=File.binread(src).lines
ranges=e.fetch("facts").filter_map do |f|
  a,b,name=f.fetch("span")
  next if (hold & (f.fetch("deps")+%w[171 iteration])).any?
  raise unless name=="Array" && a["line"]==b["line"]
  offset=lines.take(a["line"]-1).sum(&:bytesize)
  "(#{offset+a["column"]},#{offset+b["column"]})"
end
file=File.join(copy,"src/construction/send.rs")
raise if File.exist?(File.join(copy,".git"))
raise unless sha[file]=="e1b48f8cd59722781aabcf88c004cb21b189d085e8b6a3d7a2ea76a8c729fc68"
code=File.read(file)
needle="        let mut fails: Vec<(MethodCall<'a>, TypeConstruction<'c, 'a>)> = Vec::new();"
raise unless code.scan(needle).one?
patch=<<~RUST
  let sites: &[(usize,usize)] = &[#{ranges.join(",")}];
  let local;
  let method = if method_name=="Array" && self.shared.source.path==#{path.dump}
      && node.loc.expression.as_ref().is_some_and(|r| sites.contains(&(r.start,r.end))) {
      let mut o=method.overloads.as_ref().unwrap().last().unwrap().clone();
      let decls=method_decls(&o,method_name);
      assert!(decls.len()==1 && decls[0].method_name.to_string()=="::Kernel#Array");
      let doc=Ty::alias(crate::rbs::ast::TypeName::from_data(crate::rbs::ast::TypeNameData {
          absolute:true,path:vec![],name:"#{WITH_DATES ? "decoded_setting" : "document_value"}".to_string()
      }),vec![]);
      o.method_type.type_params.clear();
      o.method_type.ty.params=Some(crate::types::Params::build(vec![doc.clone()],vec![],None,Default::default(),Default::default(),None));
      o.method_type.ty.return_type=ARRAY.instance_type(vec![doc]);
      local=Entry {overloads:Some(std::rc::Rc::new(vec![o])),..method.clone()};
      &local
  } else {method};
RUST
File.write(file,code.sub(needle){patch+needle})
if WITH_DATES && ENV["PAIR"]=="1" && ENV["SHAPE"]=="1"
  coll=File.join(copy,"src/construction/collections.rs")
  raise unless sha[coll]=="25cf4baa82d49410d4056bc48ee26341e18c5655e7c51d3833d67f453da0a2bb"
  code=File.read(coll)
  needle=code.lines.grep(/pub fn synthesize_array\(/).fetch(0)
  patch=<<~RUST
    let pair;
    let hint=if hint.is_none() && self.shared.source.path==#{path.dump}
      && node.loc.expression.as_ref().is_some_and(|r| (r.start,r.end)==(6219,6296)) {
        pair=Ty::Tuple(vec![Ty::Any,Ty::Any].into());
        Some(&pair)
    } else { hint };
  RUST
  File.write(coll,code.sub(needle){needle+patch})
end
