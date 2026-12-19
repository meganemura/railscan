require "uri"
# Standalone synthetic replay in a fresh Ruby process. No server or database.
require "digest"
require "active_support/all"
raise unless ActiveSupport::VERSION::STRING=="8.2.0.alpha"
decoder=ActiveSupport::JSON.method(:decode).source_location.first
raise unless Digest::SHA256.file(decoder).hexdigest=="fa2bbafc07877c5472aa731bdd88347c8ee3252712f516476b8bfd87618cf8e9"
file=File.expand_path("app/models/embed_provider.rb",ARGV.fetch(0))
raise unless Digest::SHA256.file(file).hexdigest=="8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"
class Account
  class << self
    attr_accessor :first
  end
end
Row=Struct.new(:embed_providers)
ENV.delete("WRITEBOOK_EMBED_PROVIDERS")
Time.zone="UTC"
require file
def reset(data)
  Account.first=Row.new(data)
  EmbedProvider.instance_variable_set(:@resolution,nil)
end
def shape(p)
  p.name.is_a?(String) && p.path_prefix.is_a?(String) &&
    [p.hosts,p.attributes].all?{|xs|xs.is_a?(Array) && xs.all?(String)}
end
raw={"name"=>"2020-05-01","hosts"=>["example.test"],"path_prefix"=>"/example",
  "attributes"=>"2020-05-01T00:00:00Z"}
[false,true].each do |setting|
  ActiveSupport.parse_json_times=setting
  data=ActiveSupport::JSON.decode(JSON.generate([raw]))
  reset(data)
  providers=EmbedProvider.all
  raise unless providers.one? && shape(providers.first) && providers.equal?(EmbedProvider.all)
  p [setting,data.first["name"].class,data.first["attributes"].class,Array(data.first["attributes"]).size]
  raise unless providers.frozen? && EmbedProvider.send(:resolution).frozen?
  providers.first.hosts<<false
  raise unless providers.first.csp_sources.last=="https://false"
  raise unless providers.first.allows?(URI.parse("https://example.test/example"))==true
  raise unless providers.first.allows?(URI.parse("https://other.test/example"))==false
  raise unless EmbedProvider.all.first.hosts.last==false && !shape(EmbedProvider.all.first)
  reset(data)
  p=EmbedProvider.all.first
  p.attributes<<nil
  raise unless EmbedProvider.all.first.attributes.last.nil? && !shape(EmbedProvider.all.first)
  reset(data)
  ENV["WRITEBOOK_EMBED_PROVIDERS"]=JSON.generate(raw)
  raise unless EmbedProvider.all.one? && shape(EmbedProvider.all.first)
  %w[null false].each do |json|
    ENV["WRITEBOOK_EMBED_PROVIDERS"]=json
    raise unless EmbedProvider.all.empty? && EmbedProvider.configured?
  end
  ENV.delete("WRITEBOOK_EMBED_PROVIDERS")
end

# Mutate the source field's contents through an alias without mutating the
# frozen struct itself. Rebuilding would return the new name.
ENV.delete("WRITEBOOK_EMBED_PROVIDERS")
ActiveSupport.parse_json_times=false
data=[raw.merge("name"=>"first")]
reset(data)
first=EmbedProvider.all
raise unless first.fetch(0).name=="first"
data.first["name"]="second"
hit=EmbedProvider.all
raise unless hit.equal?(first) && hit.fetch(0).name=="first" && shape(hit.first)
reset(data)
raise unless EmbedProvider.all.fetch(0).name=="second"
puts "stale hit with well-typed provider"
