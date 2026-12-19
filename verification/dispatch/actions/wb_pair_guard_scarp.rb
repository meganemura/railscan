require "digest"
file,run=ARGV
raise unless Digest::SHA256.file(run+"/app/models/book/accessable.rb").hexdigest=="918b58c693d88d65a0d9672711d044760264668965ecd52c78ea0fb0baa21515"
raise unless Digest::SHA256.file(file).hexdigest=="7769a7a009f2433e2244618bd0238c909f8df9ce2916ac8fac7351743be5c131"
src=File.read(file)
needle="match self.type_env().var(var) {"
raise unless src.lines[188].strip==needle && src.index(needle)==src.rindex(needle,src.lines.take(189).join.bytesize)
patch=<<~RUST
  Some(t) if var=="readers" && self.shared.source.path=="app/models/book/accessable.rb"
    && node.loc.expression.as_ref().is_some_and(|r| (r.start,r.end)==(1322,1329)) =>
    self.add_typing(node, self.unwrap(&t)),
RUST
File.write(file,src.sub(needle){needle+"\n"+patch})
