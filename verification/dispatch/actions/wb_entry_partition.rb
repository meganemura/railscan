require "json"
require "digest"
root,out=ARGV
sha=Digest::SHA256.file(File.join(root,"app/models/embed_provider.rb")).hexdigest
raise unless sha=="8c8148071cbc33fd5bae85a7ec3b2e0c27cfe2c4489a58182136fd8bb62a45ec"
# Normal arrivals only. Account retrieval still runs before the ENV preference.
rows=%w[array object null false true number string missing parser_error].map do |arm|
  fallback=%w[missing parser_error].include?(arm)
  bound=case arm
        when "array" then "object element count"
        when "object" then 1
        when "missing","parser_error" then nil
        else 0
        end
  {arm:arm,origin:fallback ? "account" : "environment",
   build:fallback ? nil : "::Array[::document_value]",
   yield:fallback ? nil : "::document_value",constructor_upper:bound,
   depends:fallback ? %w[fresh dates_disabled standard_decoder] : %w[standard_json wrap_non_arrays],
   global_slot:false}
end
File.write(out,JSON.pretty_generate({source:sha,edges:[156,157,171],rows:rows,
 requires:"resolution cache miss, normal account read, ordinary dispatch, stable input, guard and map; parser errors require normal logging",
 verified:false,rename:false}))
