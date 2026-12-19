root=ARGV.fetch(0)
load File.join(__dir__,"mod216.rb")
held=ENV.fetch("HOLD","").split(",")
sig="#{root}/sig/sigfactory"
files={"story"=>File.read("tmp/pre217story.rbs"),"topic"=>File.read("#{sig}/topic.rbs"),"comment_redirect_cache"=>File.read("tmp/pre217.rbs")}
deps=%w[standard_fileutils no_noop string_paths standard_dispatch]
tx=deps+%w[closed_merge_inputs persisted_story ordinary_transaction rollback_nil]
raise unless Digest::SHA256.file("#{root}/app/models/comment_redirect_cache.rb").hexdigest=="076024d2d47f0cdef070152f2a4cfc7b5d9b0b778956413a6cc3ed51f8c348cf"
files.each do |name,body|
  unless held.intersect?(deps)
    raise name unless body.sub!(/^(  def (?:self\.delete|bust_comment_redirect_cache): .* -> )untyped$/,'\1::Array[::String]?')
  end
  if name=="topic" && !held.intersect?(tx)
    raise unless body.sub!(/^(  def unmerge!: .* -> )untyped$/,'\1(true | ::Array[::String] | nil)')
  end
  File.write("#{sig}/#{name}.rbs",body)
end
File.write("#{root}/redirect217-proof.json",JSON.pretty_generate({deps:,tx:,held:,miss:"disabled dir nil",hit:"rm_f delegates rm; list.each returns list"}))
