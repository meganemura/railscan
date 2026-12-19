require "fileutils"
load File.join(__dir__,"cache245.rb")
root=ARGV.fetch(0)
held=JSON.parse(File.read("#{root}/cache245-proof.json")).fetch("held")
stdlib=ENV.fetch("RESEARCH_RBS")
copy=File.expand_path("tmp/stdlib246")
FileUtils.cp_r(stdlib,copy) unless File.exist?(copy)
path=Dir["#{stdlib}/stdlib/fileutils/*/*.rbs"].find{|p|File.read(p).include?("def self?.rm_f:")}
source=File.read(path)
old="def self?.rm_f: (pathlist list, ?noop: boolish, ?verbose: boolish) -> void"
abort unless source.scan(old).one?
unless held.any?
  source.sub!(old,"def self?.rm_f: (pathlist) -> ::Array[::String]\n                | (pathlist list, ?noop: boolish, ?verbose: boolish) -> void")
end
File.write(path.sub(stdlib,copy),source)
sig=File.read("tmp/pre246.rbs")
old="def self.delete: (untyped short_ids) ?{ (?) -> untyped } -> untyped"
abort unless sig.scan(old).one?
sig.sub!(old,old.sub(/untyped$/,"::Array[::String]?")) if held.empty? && !ENV.fetch("HOLD","").split(",").include?("CommentRedirectCache.delete")
File.write("#{root}/sig/sigfactory/comment_redirect_cache.rbs",sig)
