load File.join(__dir__,"topic154.rb")
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
file = "app/models/topic.rb"
src = File.read("#{root}/#{file}")
deps = %w[closed_merge_inputs story_target standard_dispatch standard_subhead no_nil_stories stable_topic_through_take]
lines = []
unless held.intersect?(deps)
  src.lines[160].scan(/\bleft\./) do
    offset = src.lines.take(160).join.bytesize + Regexp.last_match.begin(0)
    lines << "#{offset}\tleft\tnonnull:::Topic"
  end
  raise unless lines.size==2
end
File.write("#{root}/left156-proof.json",JSON.pretty_generate({held:,deps:,lines:,alternatives:["subhead? implies topic.present?", "normal story.topic.stories implies nonnil"],open:[153]}))
File.write("#{root}/left.tsv",[file,*lines].join("\n")+"\n\n"+src)
File.write("#{root}/preleft.tsv",File.read("tmp/pre-left156.tsv"))
ARGV.replace([root,"preleft","left"])
load File.join(__dir__,"merge_sites.rb")
