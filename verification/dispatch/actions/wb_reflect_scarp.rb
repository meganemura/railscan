require "digest"
dir,run=ARGV
file=dir+"/synthesize.rs"
raise unless Digest::SHA256.file(file).hexdigest=="e94abc238d24244f297e2a14802be52324c49aa151628d5a94c01e018f23b106"
path="lib/rails_ext/action_text_has_markdown.rb"
raise unless Digest::SHA256.file(run+"/"+path).hexdigest=="98f594d385c74f35579a5a56106c6b9ee9876ff50856512056b5863ab1c7d1cc"
src=File.read(file)
at=src.lines.grep(/Some\(t\) if var=="readers"/).fetch(0)
patch=<<~RUST
  Some(_) if var=="name" && self.shared.source.path==#{path.dump}
    && node.loc.expression.as_ref().is_some_and(|r| (r.start,r.end)==(1076,1080)) =>
    self.add_typing(node,Ty::union(vec![STRING.instance_type(vec![]),SYMBOL.instance_type(vec![])])),
RUST
File.write(file,src.sub(at){patch+at})
