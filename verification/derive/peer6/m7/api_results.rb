require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/controllers/books_controller.rb"=>"cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba",
"app/controllers/leafables_controller.rb"=>"613f84dca42a47bcd6c56df09f031c70609c4d01a972b044f1410df16408cbe6",
"app/models/picture.rb"=>"ea906ca71641deb99982b83cfc0b800813a7e888f6de1cab8405e803d676d819",
"app/models/user.rb"=>"32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3",
"app/models/book.rb"=>"d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329",
"test/test_helpers/session_test_helper.rb"=>"33f215cd99d1ebfe00278fcf22eaefaa35e95398573f130872f6a07f78191f7a",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
libpins={
"rails/activestorage/lib/active_storage/attached/one.rb"=>"479d699e718e5d86161f2f074f14633239b6bd24e65d9da1f45d127fa933c421",
"rails/activestorage/lib/active_storage/attached/changes/purge_one.rb"=>"b2f1c96df39e28b03eaf442e15487e41f87b8abc67ccc6881936ceceb15f3d17",
"rails/activestorage/app/models/active_storage/attachment.rb"=>"b7b936d55f2837b2bb396d336bb436663befffa523b409a4b29d9bb5f1cd701c",
"rails/activestorage/app/models/active_storage/blob/representable.rb"=>"f34a0042473456af8e2b33ead9486f66e7bdb0ae62d27bb85021d95958137fe0",
"rails/activestorage/app/models/active_storage/variant.rb"=>"8720f59f3e43cee4eaebaa8a692e5c5669afcffe7f39ec9ad905f933b6e67002",
"rails/activestorage/app/models/active_storage/variant_with_record.rb"=>"a4f192233b3693a7b21d6ae1496986b5229b1b9d0f5af290f9f9fc44c89f1540",
"rails/activerecord/lib/active_record/associations/has_one_association.rb"=>"990881a3864bc1a6d68b0fbad931a6632b21c50c05452beef9b496d61f312e38",
"rails/activerecord/lib/active_record/associations/singular_association.rb"=>"14c118054b3fcbaa8744ac16fe30bae13ed97b75544a337c68e268dc8d491d6e",
"rails/activerecord/lib/active_record/insert_all.rb"=>"c990ab1775ac8fcb36169a3c80789cf1cc22a6bab91acb724c1ff885bec493f8",
"rails/activerecord/lib/active_record/relation.rb"=>"28bc2816c78f17fe10d8854fb9772a57c378e1e90ddff64f7d1cf4aa1fa88abb",
"rails/activerecord/lib/active_record/result.rb"=>"735425a59519c6a49eea9bdfaaa4892c6b8a7a8f43d756078807c877c4a29e49",
"rails/activejob/lib/active_job/enqueuing.rb"=>"994409804fae70833c2be8580932662385f98ce9c10f85e58314503d8a0674b1",
"rails/actionpack/lib/action_dispatch/middleware/cookies.rb"=>"df80220b37997fde49a3c2a6a7f54df3cbabd469ef5f3b960a2898c7b627086a",
"rails/actiontext/app/helpers/action_text/tag_helper.rb"=>"e6715b1f0d75c6cedbacc9fbe58136f668763905013e7aae8998d41def375aa1",
"tg/turbo-rails-2.0.11/app/channels/turbo/streams/broadcasts.rb"=>"a3d30d4212e19bd3873c1948be78b94530d346db5450bf18728c45efea0e5f38",
"tg/turbo-rails-2.0.11/app/jobs/turbo/streams/broadcast_job.rb"=>"15f35205b59dfe4fafa0fd415c7028cd4110155db8d553f87eaac7fa51ba8170",
}
libpins.each{|file,sha|pin("#{ARGV.fetch(3)}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","55014d76ff1739f3d925b75484821840b3beadbb93b8f57bad1c310b5ffbaece"))
e,d=JSON.parse(pin("#{prior}/certificate.json","cac84da12340d5f2a87909a9c14b0103dbba2bbbec637c2ead8852d7bff064ce"))
raise unless e==d
routes={67=>[["::String"]],71=>[["::String"]],207=>[["nil"],["nil"]],
  414=>[["::Turbo::Streams::BroadcastJob"],["false"]],
  807=>[["::ActiveStorage::Attached::One"],["::ActiveStorage::VariantWithRecord"],["::ActiveStorage::Variant"]],
  871=>[["::ActionDispatch::Cookies::CookieJar"]],
  914=>[["::ActiveRecord::Result"],["::ActiveRecord::Result"]]}
rules={71=>["::String",1001],67=>["::String",71],
  207=>["nil",1002],414=>["(::Turbo::Streams::BroadcastJob | false)",1003],
  807=>["(::ActiveStorage::Attached::One | ::ActiveStorage::Variant | ::ActiveStorage::VariantWithRecord)",1004],
  871=>["::ActionDispatch::Cookies::CookieJar",1005],914=>["::ActiveRecord::Result",1006]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,libpins:libpins,routes:routes,
  premises:{1001=>"standard rich text editor and alias, ordinary HTML render, no block escape",
  1002=>"PurgeOne#reset last send is generated has_one writer with nil, no override",
  1003=>"nonblank streamables, perform_later returns job or false",
  1004=>"stable image attachment, variable branch uses Rails variant selection",
  1005=>"CookieJar.build ordinary constructor",
  1006=>"insert_all empty result or standard SQLite exec_insert_all; tap preserves receiver"},
  withdrawal:"invalidate on adapter, dispatch, config or source change; manually enumerated branches"}))
apply_overlay(prior,out,a,e,d,rules)
File.write("#{out}/sig/api_dependencies.rbs",<<~RBS,mode:"wx")
  class ::Turbo::Streams::BroadcastJob < ::ActiveJob::Base
  end
  class ::ActiveStorage::Attached::One < ::ActiveStorage::Attached
  end
  class ::ActiveStorage::Variant
  end
  class ::ActiveStorage::VariantWithRecord
  end
  class ::ActionDispatch::Cookies
  end
  class ::ActionDispatch::Cookies::CookieJar
  end
  class ::ActiveRecord::Result
  end
RBS
require_relative "check_branch_cover"
check_branch_cover(a,routes,out)
