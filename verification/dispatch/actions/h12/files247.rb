load File.join(__dir__,"files246.rb")
root=ARGV.fetch(0)
base=JSON.parse(File.read("#{root}/cache245-proof.json"))
held=ENV.fetch("HOLD","").split(",")
facts=JSON.parse(File.read("#{root}/files246.json")).fetch("files")
rows=%w[story topic].map do |name|
  path="app/models/#{name}.rb"
  entry=facts.find{|f|f["path"]==path}
  matches=entry.fetch("calls").select{|c|c["method_decls"]==["::CommentRedirectCache.delete"] && c["kind"]=="typed"}
  abort unless matches.one? && matches.first["return_type"]=="(::Array[::String] | nil)"
  sig=File.read("tmp/pre247-#{name}.rbs")
  target=/^  def bust_comment_redirect_cache: .* -> untyped$/
  abort unless sig.scan(target).one?
  needs=base["needs"]+["CommentRedirectCache.delete",name]
  active=!needs.intersect?(held)
  sig.sub!(target){|s|s.sub(/untyped$/,"::Array[::String]?")} if active
  File.write("#{root}/sig/sigfactory/#{name}.rbs",sig)
  {path:,needs:,active:,site:matches.first}
end
File.write("#{root}/files247-proof.json",JSON.pretty_generate(rows))
