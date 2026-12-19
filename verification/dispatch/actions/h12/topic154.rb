require "digest"
require "json"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
pins = {"topic"=>"2c664eb979c4504c41715916a5f59197799bea4d43180c5dd4e4090bd8055a79","comment_redirect_cache"=>"076024d2d47f0cdef070152f2a4cfc7b5d9b0b778956413a6cc3ed51f8c348cf"}
pins.each { |name,pin| raise unless Digest::SHA256.file("#{root}/app/models/#{name}.rb").hexdigest == pin }
topic,cache,tx,persistence = %w[topic comment_redirect_cache transactions persistence].map { |f| File.read("tmp/pre-vote149/#{f}.rbs") }
rules = {entry:%w[closed_merge_inputs story_target standard_dispatch],cache:%w[standard_fileutils no_noop],tx:%w[ordinary_transaction standard_yield rollback_nil],destroy:%w[standard_destroy]}
ok = rules.transform_values { |deps| !held.intersect?(deps) }
if ok[:destroy]
  persistence.sub!(/(def destroy!: .* -> )untyped$/) { $1+"self" } or raise
end
if ok[:tx]
  tx.sub!("def transaction: (**untyped options)", "def transaction: [A] (**untyped options) { (untyped) -> A } -> A?\n                 | (**untyped options)") or raise
end
if ok[:cache]
  [cache,topic].each do |text|
    text.sub!(/(def (?:self.delete|bust_comment_redirect_cache): .* -> )untyped$/) { $1+"::Array[::String]?" } or raise
  end
end
if ok[:entry]
  topic.sub!("def take: (untyped story, untyped action) ?{ (?) -> untyped } -> untyped","def take: (::Story story, ::String action) ?{ (?) -> untyped } -> ::Topic?") or raise
  %w[merge! unmerge!].each do |name|
    type = name=="merge!" ? "(true | ::Array[::Story] | nil)" : "(true | ::Array[::String] | nil)"
    topic.sub!(/^  def #{name}: .*$/) do |line|
      line.sub!("untyped story","::Story story")
      line.sub!(/ -> untyped$/, " -> #{type}") if ok[:tx] && (name=="merge!" || ok[:cache])
      line
    end or raise
  end
end
%w[topic comment_redirect_cache active_record/transactions active_record/persistence].zip([topic,cache,tx,persistence]).each { |f,text| File.write("#{root}/sig/sigfactory/#{f}.rbs",text) }
File.write("#{root}/topic154-proof.json",JSON.pretty_generate({pins:,held:,rules:,ok:}))
