# Frozen app replay. Reuse the two normal records of lb_cache_options.
require "digest"
require "rbs"
require "json"
root,out=ARGV
pins={"helpers/interval_helper"=>"908cb64989a9980ca23897f2ab76e73fc9e1f8402244f79c34e4231f1d769f5f",
"controllers/users_controller"=>"612f45a8c4c3ac719914f94f3a73189347e0418331ef16fe624cdc234ae92f65",
"controllers/mod/mod_controller"=>"f477716ea615dc9776ffe5ac40fb5cb5bd0fe7e3c120b0ffbbbe902b33f8c723",
"models/flagged_commenters"=>"4788221a0acfb7f2edd724a4469ff9c8ef2d08051ed24e33baa391668cb8f5f0"}
pins.each{|path,h|raise path unless Digest::SHA256.file("#{root}/app/#{path}.rb").hexdigest==h}
paths=Dir["#{root}/app/**/*.rb"]
edges=paths.flat_map{|path|File.readlines(path).each_with_index.filter_map{|s,i|[path,i+1,s.strip] if s.include?("IntervalHelper.interval_start")}}
raise unless edges.size==3
sig=File.read("#{root}/sig/sigfactory/interval_helper.rbs")
shape=sig.lines.find{|s|s.include?("def time_interval:")}.split(" -> ").last.strip
raise unless shape.include?("dur: ::Integer") && shape.include?("placeholder: false")
units={"hour"=>"Numeric","day"=>"Numeric","month"=>"Integer","year"=>"Integer"}
held=ENV["HOLD"]
time="(::Time | ::ActiveSupport::TimeWithZone)"
requirements=%w[core interval_constants closed_entries no_mutation native_public_send standard_ago]+units.keys
active=!requirements.include?(held)
reader=active && held!="initialization"
{"interval_helper"=>["def self.interval_start: (untyped length) ?{ (?) -> untyped } -> untyped","def self.interval_start: (#{shape} length) ?{ (?) -> untyped } -> #{time}",active],
 "flagged_commenters"=>["def period: () ?{ (?) -> untyped } -> untyped","def period: () ?{ (?) -> untyped } -> #{time}",reader]}.each do |name,(from,to,use)|
  file="sig/sigfactory/#{name}.rbs"
  s=File.read("#{root}/#{file}")
  raise unless s.scan(from).one?
  s=s.sub(from,to) if use
  RBS::Parser.parse_signature(s)
  File.write("#{out}/#{file}.new",s)
  File.rename("#{out}/#{file}.new","#{out}/#{file}")
end
File.write("#{out}/dispatch.json",JSON.pretty_generate({edges:,pins:,units:,requirements:,held:,active:,reader:,verified:false}))
