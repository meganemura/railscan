# Research-only copies. Tag the origin of the expected type at consume,
# not its shape: a uniform rest parameter may itself have tuple elements.
require "digest"
require "fileutils"
steep,scarp,out=ARGV
rb=steep+"/lib/steep/type_inference/send_args.rb"
rs=scarp+"/src/type_inference/send_args.rs"
raise unless Digest::SHA256.file(rb).hexdigest=="ec9b0b5c60255fc958023621b17bbe3de682dd891f03176d68725dd013725aac"
raise unless Digest::SHA256.file(rs).hexdigest=="d03b8f69838d6d70b0e1da3efebee5241a1aa92fb2e666986c051b5223eaa570"
raise if File.exist?(out)
FileUtils.mkdir_p(out+"/steep/type_inference")
a=File.read(rb)
a.sub!(/(class NodeTypePair.*?def initialize\(node:, type:)\)/m,"\\1, consumed: false)\n            @consumed = consumed") or raise
a.sub!("def node_type\n","def node_type\n            return type if @consumed\n") or raise
a.sub!("value.node, type: ty)","value.node, type: ty, consumed: true)") or raise
a.sub!("when AST::Types::Tuple\n                  ts, args", <<~RUBY.chomp.gsub("\n","\n                ")) or raise
  when AST::Types::Nil
    _, args = args.consume(0, node: value.node)
    yield PositionalArgs::NodeTypePair.new(node: value.node, type: type, consumed: true)
  when AST::Types::Tuple
    ts, args
RUBY
File.write(out+"/steep/type_inference/send_args.rb",a)
b=File.read(rs)
b.sub!("NodeTypePair { node: &'a Node, ty: Ty }","NodeTypePair { node: &'a Node, ty: Ty, consumed: bool }") or raise
b.sub!("NodeTypePair { node, ty } if","NodeTypePair { node, ty, consumed: false } if") or raise
b.sub!("NodeTypePair { node, ty }, &mut f","NodeTypePair { node, ty, consumed: true }, &mut f") or raise
b.sub!("node: n,\n                                            ty: t.clone(),","node: n,\n                                            consumed: false,\n                                            ty: t.clone(),") or raise
b.sub!("NodeTypePair { node, ty } => format!","NodeTypePair { node, ty, .. } => format!") or raise
b.sub!("Some(Ty::Tuple(types)) =>", <<~RUST.chomp.gsub("\n","\n                    ")) or raise
  Some(Ty::Nil) => {
      args = args.consume(0, node).1;
      yield_item(ArgItem::NodeTypePair { node, ty: Ty::Nil, consumed: true }, &mut f);
  }
  Some(Ty::Tuple(types)) =>
RUST
File.write(out+"/send_args.rs",b)
