require_relative "return_replay"
app,base,out,lib=ARGV
pins={
 "tmp/r91/rails/activestorage/app/models/active_storage/blob.rb"=>"7b100e9875087c366d75cdc2585c181b93cf86c741acd0c350e814d89a3c2140",
 "tmp/r91/as_locked/activesupport/lib/active_support/core_ext/class/attribute.rb"=>"a9519e3ef9803f3b1e25f8fc82c946ea8044435527113f92e0de04a2c9ffcc2e",
 "tmp/r91/macroproof/persistence.rb"=>"160a406910c707f2bf9daf77882a4d1c5bf3b395249a4f8bc678611cfcf7fc05",
 "#{lib}/activemodel_lib_active_model_secure_password.rb"=>"3ae699a5136e067b5ea7f21e1ac123e5fe3e111aed9a9a5387e6bd78d4f4369f",
 "#{lib}/activerecord_lib_active_record_token_for.rb"=>"65f45313e98c3df4398c31e8ca862d96705fbe51989897f5dfb80d90662c89d0",
 "#{app}/app/models/user.rb"=>"32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3"}
pins.each{|f,s|pin(f,s)}
pin("#{base}/ledger.json","5fe4dc26d88ed21677d11e8d2b8a13ead1f91a5c32651780304178a8b5bb4972")
def tap_of(x)
  {tap:{receiver:x}}
end
blob="::ActiveStorage::Blob"
build=tap_of("allocate")
created=tap_of(build)
sites={
 "#{blob}.build_after_unfurling"=>[build,blob,[]],
 "#{blob}.create_after_unfurling!"=>[created,blob,[1]],
 "#{blob}.create_and_upload!"=>[tap_of(created),blob,[1,2]],
 "#{blob}.create_before_direct_upload!"=>["allocate",blob,[]],
 "#{blob}.compose"=>[build,blob,[]],
 "#{blob}.scope_for_strict_loading"=>[{branch:{yes:"includes",no:"all"}},"#{blob}::ActiveRecord_Relation",[]],
 "#{blob}.service?"=>["predicate","bool",[]],
 "#{blob}.services?"=>["predicate","bool",[]],
 "::User.find_by_password_reset_token"=>["lookup","::User?",[]],
 "::User.find_by_password_reset_token!"=>[{requireHit:{query:"lookup"}},"::User",[]]}
links,after,good=return_replay(base,out,sites)
bad=good.flat_map do |row|
  c=row[:cert]
  [row.merge(body:{branch:{yes:"lookup",no:"allocate"}})]+
    ([{resolved:"other"},{decoded:"untyped"}]+c[:needs].map{|k|{active:c[:needs]-[k]}}).map{|v|row.merge(cert:c.merge(v))}
end
file="#{out}/cases.json"
File.write(file,JSON.generate(good+bad))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"ApiExit.lean"),file)
raise log[0,250] unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)==[true]*good.size+[false]*bad.size
File.write("#{out}/ledger.json",JSON.pretty_generate({pins:pins,sites:sites,links:links,rules:{},requires:[
  "standard scoped dispatch, successful Rails single-record allocation, ordinary tap and no block replacement",
  "stable Blob model and relation, ordinary service truth test, scalar User reset IDs with normal token checks",
  "manual source to model mapping, return only; no input, persistence or upload success guarantee"]}))
stats=after.values.filter_map{|_,m,l|slots(m).values if l}
p [sites.size,links.size,bad.size,stats.flatten.count(true),stats.map{|a|a.all? ? :full : a.any? ? :partial : :empty}.tally]
