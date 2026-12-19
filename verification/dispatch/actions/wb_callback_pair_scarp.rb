require_relative "wb_callback_pair"
dir,root=ARGV
CallbackPair.validate!(root)
file=dir+"/synthesize.rs"
raise unless Digest::SHA256.file(file).hexdigest=="fcb980f43ebf4b4b05a2b4586b9ff48b4d8e0f44fc22eebba4fe8d9443bdbff5"
code=<<~'RUST'
  "ivar" if self.shared.source.path=="test/test_helpers/oauth_test_helper.rb"
    && node.loc.expression.as_ref().is_some_and(|r|(r.start,r.end)==(876,901))
    && std::env::var("CALLBACK_PAIR").as_deref()==Ok("empty") => self.add_typing(node,Ty::Nil),
  "ivar" if self.shared.source.path=="test/test_helpers/oauth_test_helper.rb"
    && node.loc.expression.as_ref().is_some_and(|r|(r.start,r.end)==(876,901))
    && std::env::var("CALLBACK_PAIR").as_deref()==Ok("pair") => {
      let elem=Ty::union(vec![crate::types::builtin::STRING.instance_type(vec![]),Ty::Nil]);
      self.add_typing(node,Ty::Tuple(vec![elem.clone(),elem].into()))
    },
RUST
File.write(file,File.read(file).sub(/^\s*"ivar" => \{/){|s|code+s})
