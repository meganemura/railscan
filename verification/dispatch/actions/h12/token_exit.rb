require "json"
require "digest"
require "rbs"
base,out=ARGV
pins={"comment"=>"6f32e40e067bab28f1f251874563ea640ba2e877f5c2074807810723158f6020","hotspot_doc"=>"0c2fe8b153ff330d554caf26a0240c8e57e2fc6172a3c13a5e23a630dcc32ae0"}
pins.each{|model,h|raise unless Digest::SHA256.file("#{out}/app/models/#{model}.rb").hexdigest==h}
held=ENV.fetch("HOLD","").split(",")
token=%w[standard_map stable_tokens no_ensure_return closed_comment_collection]
fields=token+%w[sqlite_fts_strings stable_data_readers no_token_mutation]
docs=%w[stable_recalculate normal_self ordinary_new stable_doc_dispatch]
extra=<<~RBS
  interface _TokenFields
    def comment: () -> ::Comment
    def tokens: () -> ::Array[::String]
    def count: () -> ::Integer
    def terms: () -> ::Array[::String]
  end
RBS
narrow=(held & fields).empty?
item=narrow ? "(::Comment::Tokens & ::_TokenFields)" : "::Comment::Tokens"
rows=[]
pins.each_key do |model|
  sig=File.read("#{base}/#{model}.rbs")
  rules=model=="comment" ? {"self.tokenize"=>[token,"::Array[#{item}]"]} :
    {"recalculate"=>[docs,"self"],"self.build_all"=>[token+docs,"::Array[::HotspotDoc]"]}
  rules.each do |name,(deps,type)|
    orig=sig.lines.grep(/^  def #{Regexp.escape(name)}: .* -> untyped$/)
    raise name unless orig.one?
    active=(held & deps).empty?
    sig=sig.sub(orig.first,orig.first.sub(/untyped$/,type)) if active
    rows<<{model:,name:,type:,deps:,active:}
  end
  RBS::Parser.parse_signature(sig)
  File.write("#{out}/sig/sigfactory/#{model}.rbs",sig)
end
File.write("#{out}/sig/token_fields.rbs",narrow ? extra : "")
File.write("#{out}/token-proof.json",JSON.pretty_generate({pins:,rows:,fields:,narrow:,held:,verified:false}))
