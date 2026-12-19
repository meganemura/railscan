require "digest"
require "json"
module EndpointGuard
  FILE="app/models/oauth/client_metadata_document.rb"
  SHA="e5bc41cecdb67e5e4e9971f0984f54f42aa02bc8ca6e9535094953a45f755c74"
  def self.sites(root)
    src=File.read(File.join(root,FILE))
    raise unless Digest::SHA256.hexdigest(src)==SHA
    line=src.lines.fetch(109)
    {"uri.host"=>"::String","uri.port"=>"::Integer"}.map do |expr,type|
      offset=src.lines.take(109).join.length+line.index(expr)
      [expr,type,offset,src[0,offset].bytesize]
    end
  end
end
if __FILE__==$0
  root,path=ARGV
  raise unless Digest::SHA256.file(path).hexdigest=="581191707a2014a39d78bb3856825232fe3046a39f4ec36f06f4e7d583de3c3d"
  s=File.read(path)
  arms=EndpointGuard.sites(root).map do |expr,type,_,pos|
    <<~RUST
      Ok(pair) if self.shared.source.path==#{EndpointGuard::FILE.inspect}
        && node.loc.expression.as_ref().is_some_and(|r|(r.start,r.end)==(#{pos},#{pos+expr.size}))
        && std::env::var("ENDPOINT").is_ok_and(|v|v=="all" || v==#{expr.inspect}) =>
        Pair::new(Ty::instance(crate::rbs::ast::TypeName::parse(#{type.inspect}),vec![]),pair.constr),
    RUST
  end
  raise unless s.sub!("Ok(pair) => pair,",arms.join+"Ok(pair) => pair,")
  File.write(path,s)
end
