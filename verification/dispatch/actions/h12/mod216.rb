load File.join(__dir__,"move215.rb")
require "prism"
root=ARGV.fetch(0)
held=ENV.fetch("HOLD","").split(",")
base=File.read("tmp/pre216.tsv")
files=%w[app/models/topic.rb app/controllers/mod/stories_controller.rb]
deps=%w[closed_merge_inputs persisted_story stable_dispatch callback_8 no_nil_stories stable_topic_until_take]
rows=[]
records=files.map do |file|
  src=File.read("#{root}/#{file}")
  used=base.split("\0").find{|r|r.lines.first.chomp==file}&.split("\n\n")&.first.to_s.lines.drop(1).map(&:to_i)
  lines=[]
  stack=[Prism.parse(src).value]
  while n=stack.pop
    stack.concat(n.compact_child_nodes)
    line=n.location.start_line
    offset=n.location.start_offset
    next if used.include?(offset)
    if file==files.first
      next unless line==161 && Prism::LocalVariableReadNode===n && n.name==:left
      # If was_headline, line 153 read .stories normally. Otherwise
      # Story#subhead? returned truthy and its topic was present.
      need=(deps-["callback_8"])+%w[ensure_preserves_return]
      alternatives=[["callback_8"],["normal_153","subhead_implies_topic"]]
      label="nonnull:::Topic"
    else
      next unless Prism::InstanceVariableReadNode===n && n.name==:@story && line!=8
      next unless (14..104).cover?(line)
      alternatives=[[]]
      need=%w[find_story_bang stable_story closed_mod_actions persisted_story]
      label="::Story"
      if [98,100].include?(line)
        need+=deps
        label+="\t::_PopulatedTopic"
      end
    end
    active=!held.intersect?(need) && alternatives.any?{|a|!held.intersect?(a)}
    rows<<{file:,line:,offset:,need:,alternatives:,label:,active:}
    lines<<"#{offset}\t#{n.name}\t#{label}" if active
  end
  [file,*lines].join("\n")+"\n\n"+src
end
File.write("#{root}/mod216-proof.json",JSON.pretty_generate(rows))
File.write("#{root}/pre216.tsv",base)
File.write("#{root}/mod216.tsv",records.join("\0"))
ARGV.replace([root,"pre216","mod216"])
load File.join(__dir__,"merge_sites.rb")
