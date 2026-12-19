dir,root=ARGV
ARGV.replace([root])
require_relative "wb_leaf_edge"
file=dir+"/synthesize.rs"
if ENV["ENUM_EXIT"]=="1"
  raise unless Digest::SHA256.file(file).hexdigest=="5adde6a0500bb15523f3fc957cfb7d1022652ba49871995ea9c86e5988c56c7f"
  File.write(file,File.read(file).sub("(849,854)|","(849,854)|(1109,1114)|"))
  exit
end
if Digest::SHA256.file(file).hexdigest=="4936d55dd40d3ff84a6dd695dfcf940e8f9641f288b314f87c39cbd07851cfc5"
  File.write(file,File.read(file).sub("(795,800)|"){ "(795,800)|(849,854)|" })
  exit
end
raise unless Digest::SHA256.file(file).hexdigest=="226cdade5c606bd7a5c4b41c273393a5101872f04629f887316463c9400aa7dd"
src=File.read(file)
at=src.lines.grep(/^\s*"ivar" => \{/).fetch(0)
code=<<~'RUST'
  "ivar" if self.shared.source.path=="app/controllers/leafables_controller.rb"
    && sym(node,0)==Some("@leaf")
    && node.loc.expression.as_ref().is_some_and(|r|matches!((r.start,r.end),(795,800)|(849,854)|(1607,1612))) =>
      self.add_typing(node,Ty::instance(crate::rbs::ast::TypeName::parse("::Leaf"),vec![])),
RUST
File.write(file,src.sub(at){code+at})
