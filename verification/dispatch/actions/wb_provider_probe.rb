require "digest"
path=File.expand_path("app/models/embed_provider.rb",ARGV.fetch(0))
raise unless Digest::SHA256.file(path).hexdigest=="8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"
require path
input=["X"]
provider=EmbedProvider.new(name:"test",hosts:input,path_prefix:"/")
providers=[provider].freeze
cache=EmbedProvider::Resolution.new([],[],providers).freeze
input << 1
raise unless provider.hosts==["x"]
begin
  cache.providers << 2
  raise "outer mutable"
rescue FrozenError
end
cache.providers.first.hosts << 3
raise unless provider.hosts.last==3 && provider.csp_sources==["https://x","https://3"]
raise unless EmbedProvider::Resolution.new.providers.nil?
puts "input isolated, outer frozen, nested mutation reaches reader, interpolation still String, public struct nullable"
