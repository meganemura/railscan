require "json"
require "rbs"
require_relative "inputs238"
root=ARGV.fetch(0)
sources,files,holds,inputs=Inputs238.read(root,"verify230")
path="app/models/mastodon_app.rb"
key=[path,59,"::MastodonApp","token_and_user_from_code",false]
abort unless holds.one?{|row|row.first==key}
deps=%w[default_json scalar_access hash_lookup immutable_reads standard_present standard_errors unmodified_arrays]
held=deps & ENV.fetch("HOLD","").split(",")
rbs=File.read("tmp/pre241.rbs")
old="(::ActiveModel::Error | ::Array[nil] | ::Array[untyped] | nil)"
new="(::ActiveModel::Error | [dispatch_json, dispatch_json] | nil)"
abort unless rbs.scan(old).one?
unless held.any?
  rbs.sub!(old,new)
  rbs << "\ntype dispatch_json = nil | bool | ::Integer | ::Float | ::String | ::Array[dispatch_json] | ::Hash[::String, dispatch_json]\n"
end
RBS::Parser.parse_signature(rbs)
File.write("#{root}/sig/sigfactory/mastodon_app.rbs",rbs)
File.write("#{root}/json241-proof.json",JSON.pretty_generate({key:,inputs:,deps:,held:,exits:{73=>"nil",89=>"nil",93=>"pair",97=>"nil pair",99=>"error",101=>"error",103=>"error"}}))
