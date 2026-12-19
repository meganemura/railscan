require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"test/test_helper.rb"=>"bf2d17ef15e6705bf5128eb8783fa0e2d5eb2c3ca0674ae306b4197461a780e8",
"test/test_helpers/oauth_test_helper.rb"=>"94145166342233d48d330b427846b3e06138b8c023e45c9c78594ac37471c7e0",
"test/test_helpers/client_metadata_document_test_helper.rb"=>"b1775e6fb61033128b9cd4e431ae21e845416c8e8efd4f893735a120b77451e6",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
libs={
"rails/testing/setup_and_teardown.rb"=>"8a5b358f49f2aa0ba5fd47ac5aab73f207761f70af9c42ee6605eadb031589f9",
"rails/callbacks.rb"=>"8f69f2526606cd977482a1e14956066d9c18ae535231f090c627557448b65505",
"expectation.rb"=>"5ff118ff24b82033cbe1ff074707923da03434e75b7995b0e048a4f5f7c87c81",
"object_methods.rb"=>"8bc48955d7650784a53e71d35c2aa1f4a6dd3a02e24887b91e59a44a6a25f921",
}
libs.each{|file,sha|pin("#{ARGV.fetch(3)}/#{file}",sha)}
a=JSON.parse(pin("#{prior}/decoded.json","9306ed6325a60f646018c1a12dd4a6de9f2eeb52c97ebc3c1969c85a52dafeb9"))
e,d=JSON.parse(pin("#{prior}/certificate.json","6dfd0635f842d8e895228cfb8384b8cb1e12cd32e0a5c6a180678078e287cfe6"))
raise unless e==d
routes={238=>[["::Mocha::Expectation"]],
  244=>[["singleton(::ActiveSupport::TestCase)"]],245=>[["::Array[::Class]"]],
  766=>[["singleton(::ActiveSupport::TestCase)"]],767=>[["::Array[::Class]"]]}
rules={238=>["::Mocha::Expectation",237,1001],
  244=>["singleton(::ActiveSupport::TestCase)",1002],245=>["::Array[::Class]",244,1003],
  766=>["singleton(::ActiveSupport::TestCase)",1002],767=>["::Array[::Class]",766,1003]}
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({
  rules:rules,pins:pins,libs:libs,routes:routes,
  premises:{1001=>"Mocha 3.1.0 stubs with one symbol returns expectation, returns(*values) returns self, not the future stub payload",
    1002=>"closed test entrypoint includes both modules on ActiveSupport::TestCase, no other calls to included",
    1003=>"ordinary Rails setup then teardown registration: set_callback -> __update_callbacks -> descendants.prepend(self).reverse_each; class elements, no escape or incompatible mutation, callbacks deferred"},
  withdrawal:"retract dependent slots on new inclusion, dispatch, descendants, source or library changes"
}))
apply_overlay(prior,out,a,e,d,rules)
File.write("#{out}/sig/mock_dependency.rbs","class ::Mocha::Expectation\nend\n",mode:"wx")
require_relative "check_branch_cover"
check_branch_cover(a,routes,out)
