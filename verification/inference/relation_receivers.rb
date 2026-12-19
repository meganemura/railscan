# frozen_string_literal: true
require "fileutils"
require "json"
require "digest"
require "rbs"
app,base,target = ARGV
raise if File.exist?(target)
FileUtils.cp_r(base,target)
mod = "::ActiveRecord::Scoping::Named::ClassMethods"
models = JSON.parse(File.read("#{app}/.sigfactory/facts.json")).fetch("models").map { _1.fetch("name") }
ledger = []
Dir["#{target}/sig/**/*.rbs"].each do |file|
  text = File.read(file)
  next unless text.include?("::ActiveRecord_Relation <")
  models.each do |model|
    next unless text.include?("class ::#{model}::ActiveRecord_Relation <")
    header = text.lines.find { _1.start_with?("class ::#{model} <") }
    next unless header
    line = "  extend #{mod}[::#{model}::ActiveRecord_Relation]"
    next if text.include?(line)
    text.sub!(header,header+line+"\n")
    ledger << {model:,line:,file:file.delete_prefix(target),origin:Digest::SHA256.file(file).hexdigest}
  end
  RBS::Parser.parse_signature(text)
  File.write(file,text)
end
File.write("#{target}/receivers.json",JSON.pretty_generate({ledger:,verified:false,
  requires:"ordinary inherited all on Rails models, receiver-specific relation classes, no redefinition or new descendants"}))
p ledger.map { _1[:model] }
