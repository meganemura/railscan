require "digest"
require "json"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
file="app/models/story.rb"
src=File.read("#{root}/#{file}")
pins={file=>"5890f4292b35313b4af138340d70dc91de0772be1bb894213c6cce474d3dbbaa","app/controllers/suggestions_controller.rb"=>"8a02cbc6066718cd28cf45cfecd5724a5014be3b4835b74165d38ef47558af1d"}
raise unless pins.all?{|f,h|Digest::SHA256.file("#{root}/#{f}").hexdigest==h}
args=%w[closed_create stable_user positive_guard validated_title string_cast]
counts=%w[loaded_titles nonnull_string stable_keys private_hash core_integer core_sort]
active=!held.intersect?(counts)
rows=[]
if active
  offset=src.b.index("title_votes.sort_by")
  rows<<"#{offset}\ttitle_votes\tstring_counts"
end
base=File.read("tmp/pre185.rbs")
body=base.sub(/^  def save_suggested_title_for_user!: .*$/) do |sig|
  inputs=held.intersect?(args) ? "untyped title, untyped user" : "::String title, ::User user"
  result=if held.include?("core_reverse_each")
    "untyped"
  elsif active
    "::Array[[::String, ::Integer]]?"
  else
    "::Array[[untyped, untyped]]?"
  end
  "  def save_suggested_title_for_user!: (#{inputs}) ?{ (?) -> untyped } -> #{result}"
end
raise if base==body
File.write("#{root}/sig/sigfactory/story.rbs",body)
File.write("#{root}/count185.json",JSON.pretty_generate({pins:,args:,counts:,held:,rows:,normal:"sorted array",jump:"nil at 900",iterator:"core_reverse_each"}))
File.write("#{root}/counts.tsv",[file,*rows].join("\n")+"\n\n"+src)
File.write("#{root}/pre185.tsv",File.read("tmp/pre185.tsv"))
ARGV.replace([root,"pre185","counts"])
load File.join(__dir__,"merge_sites.rb")
