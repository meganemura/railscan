require_relative "mint_replay"
require_relative "overlay"
require "open3"
require "fileutils"
app,prior,out=ARGV
pins={
"app/controllers/concerns/authentication.rb"=>"49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755",
"app/controllers/sessions/transfers_controller.rb"=>"793c473b371a40f2df0c9490dcd58749c23d148ad6d6d62a64501c62e0aacf16",
"app/models/leaf.rb"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
"app/models/leafable.rb"=>"68b52259a2474c84ce7ee387614ee426e9aabb1ec11435c5009384f362665903",
"app/models/user.rb"=>"32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3",
"app/models/user/transferable.rb"=>"ca6f36c2b125f01a170ae8f45d1319dfe2581c54d72c343693e9815b19069a8f",
"db/schema.rb"=>"2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408",
"Gemfile.lock"=>"b8722006a1b9257352e356b0ffdbc9cffb80c65472e0ab48c9969fca98dc364c",
}
pins.each{|file,sha|pin("#{app}/#{file}",sha)}
require "prism"
pin(ARGV.fetch(3),"f25016ada10b1f9b0e55b5a896bb44289dcc8ab3aed3415c4d1ab1d3c5406d6b")
a=JSON.parse(pin("#{prior}/decoded.json","7a16fcd98eee6f1ed7953d0945497e384aa8a7d2f81768a1391a6a6512a7b4eb"))
e,d=JSON.parse(pin("#{prior}/certificate.json","a8851b864be5fc2cc6eb0f72fa538653de244dc86b51d6ea08532c233eb86ed8"))
raise unless e==d
log,ok=Open3.capture2e("lean",File.join(__dir__,"MacroNames.lean"))
raise log unless ok.success? && !log.include?("sorryAx")
names=[141,143,145].map{|i|a.fetch(i-2)["key"][2].to_sym}
calls=Hash.new{|h,k|h[k]=[]}
manifest=Dir.chdir(app) do
  Dir["app/controllers/**/*.rb"].sort.filter_map do |path|
    next unless File.read(path).match?(Regexp.union(names.map(&:to_s)))
    pins[path]=Digest::SHA256.file(path).hexdigest
    tree=Prism.parse_file(path)
    raise unless tree.success?
    tree.value.breadth_first_search do |n|
      if n.is_a?(Prism::CallNode) && names.include?(n.name)
        raise if n.receiver || n.block
        calls[n.name]<<n.arguments&.slice
      end
      false
    end
    "#{pins[path]}  #{path}\n"
  end.join
end
raise unless Digest::SHA256.hexdigest(manifest)=="5882609cf591d4291f81009c3c3912d190329bd9f755cd665b74de5ecd0cdd2e"
raise unless names.map{|n|calls[n].size}==[6,11,1]
raise unless calls[names[1]].delete("**options")
calls[names[1]].concat(calls[names[2]])
rules={}
names.each_with_index do |name,i|
  types=calls.fetch(name).compact.map do |arg|
    case arg
    when /\Aonly: :\w+\z/ then "::Symbol"
    when /\Aonly: %i\[ [a-z ]+ \]\z/ then "::Array[::Symbol]"
    else raise arg
    end
  end.uniq.sort
  rules[141+2*i]=[types.join(" | "),1001]
  rules[142+2*i]=["::Array[::Symbol]",1002]
end
[786,811,861].each{|id|rules[id]=["::String?",1003]}
rules.merge!(909=>["true?",1004],917=>["::String",1005],918=>["::String",1005])
Dir.mkdir(out)
File.write("#{out}/ledger.json",JSON.pretty_generate({rules:rules,pins:pins,calls:calls,
  premises:{1001=>"closed controller DSL, direct calls and forwarded options",1002=>"standard Rails options extraction then each over symbol names; no block or mutation",
  1003=>"standard delegate to leaf, nullable title on normal return; absent receiver may raise",
  1004=>"update! returns true normally, transaction rollback may return nil",
  1005=>"normal signed_id string on persisted record; controller route id string"},
  withdrawal:"invalidate on changed callbacks, call sites, user dispatch or database facts; manual lowering"}))
apply_overlay(prior,out,a,e,d,rules)
