require_relative "document_boundary"
require "active_support/all"

# Exact application revision, isolated test process. Only decoder and coder
# are loaded over the local Active Support runtime.
dir = ARGV.fetch(0)
{
  "serialization.rb"=>"5a8d2a74760e682bd7baa093c63a1824ff9c6b7824100e7038a28282f32cb46c",
  "decoding.rb"=>"fa2bbafc07877c5472aa731bdd88347c8ee3252712f516476b8bfd87618cf8e9",
  "json.rb"=>"76d687d2d1739b9bd86ac8f331db6e7dfd71ef1d193438302305100afa6b3c64"
}.each do |name,sha|
  path = File.join(dir,name)
  raise unless Digest::SHA256.file(path).hexdigest==sha
  load path unless name=="serialization.rb"
end
coder = ActiveRecord::Coders::JSON.new
raw = '[{"when":"2024-01-01"}]'
[nil,false,true].each do |setting|
  ActiveSupport.parse_json_times = setting
  env = JSON.parse(raw)
  db = coder.load(raw)
  raise unless env.first["when"].is_a?(String)
  raise unless db.first["when"].is_a?(setting ? Date : String)
  p [setting,env.first["when"].class,db.first["when"].class]
end
opts = {parse_times: :unknown,plain_decoder:true,fresh:true}
raise unless DocumentBoundary.branches(opts)=={parsed: :wrapped_document,missing: :hold,parser_error: :hold}
raise unless DocumentBoundary.branches(opts.merge(parse_times:nil))[:missing]==:document
raise unless DocumentBoundary.branches(opts.merge(parse_times:false,fresh:false))[:parser_error]==:hold
raise unless DocumentBoundary.branches(opts.merge(plain_decoder:false)).values.uniq==[:hold]
