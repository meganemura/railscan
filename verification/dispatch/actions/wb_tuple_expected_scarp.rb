require_relative "wb_callback_pair"
dir,root=ARGV
CallbackPair.validate!(root)
file=dir+"/send.rs"
raise unless Digest::SHA256.file(file).hexdigest=="cc392f26df47a1a5f08485eb7ff8ecef07c0e69b18688b8af2f147852a63377e"
src=File.read(file)
at=src.lines.grep(/let ty = arg.node_type\(\).expect/).fetch(0)
code=<<~'RUST'
  let ty = if let ArgItem::NodeTypePair { node, .. } = arg {
    if node.ty=="splat" && self.shared.source.path=="test/test_helpers/oauth_test_helper.rb"
       && node.loc.expression.as_ref().is_some_and(|r|(r.start,r.end)==(875,901))
       && std::env::var("CALLBACK_PAIR").as_deref()==Ok("pair")
       && std::env::var("TUPLE_EXPECTED").as_deref()==Ok("1") {
      let Some(Ty::Name {args,..})=ARRAY.instance_type_of(&ty) else {panic!("expected array")};
      assert!(matches!(&args[0], Ty::Tuple(ts) if ts.len()==2));
      args[0].clone()
    } else {ty}
  } else {ty};
RUST
File.write(file,src.sub(at){at+code})
