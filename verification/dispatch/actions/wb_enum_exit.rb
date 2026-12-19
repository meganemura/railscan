require "digest"
require "fileutils"
require "json"
require "rbs"
root,rails,prior,out=ARGV
raise if File.exist?(out)
pins={
  root+"/app/models/leaf.rb"=>"6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca",
  rails+"/enum.rb"=>"d7752d205d3d58cecb99ec8f9126661a3cf9228791aa071a2bf5af5b7f5bc74c",
  rails+"/persistence.rb"=>"160a406910c707f2bf9daf77882a4d1c5bf3b395249a4f8bc678611cfcf7fc05",
  rails+"/transactions.rb"=>"554f7c061e14b7c38b95395a9d96bd210023355019bea1e91d88cc309354684e"}
pins.each{|p,h|raise p unless Digest::SHA256.file(p).hexdigest==h}
sig=File.read(prior+"/leaf.rbs")
raise unless sig.match?(/^  def update!: .* -> true\?$/)
hold=ENV.fetch("HOLD","").split(",")
rules=%w[active! trashed!].to_h do |m|
  [m,[m,"enum","lookup","update!","save!","transaction"]]
end
raise unless (hold-rules.values.flatten).empty?
rules.each do |m,deps|
  next if deps.intersect?(hold)
  old="  def #{m}: () ?{ (?) -> untyped } -> untyped"
  raise unless sig.lines.count{|l|l.chomp==old}==1
  sig.sub!(old,old.sub(/untyped$/,"true?"))
end
RBS::Parser.parse_signature(sig)
FileUtils.cp_r(prior,out)
FileUtils.cp(prior+".json",out+".json")
File.write(out+"/leaf.rbs",sig)
sha=Dir.chdir(out){Digest::SHA256.hexdigest(Dir["**/*.rbs"].sort.map{|p|p+"\0"+Digest::SHA256.file(p).hexdigest}.join)}
File.write(out+".enum.json",JSON.pretty_generate({pins:pins,dependencies:rules,hold:hold,sha:sha,
  assumes:["standard enum generation and stable lookup","normal update! via save! or absorbed rollback before status assignment"],
  persisted_state:"unknown",verified:false,rename:false}))
puts sha
