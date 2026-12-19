require "json"
require "digest"
require "prism"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
sites = []
Dir["#{root}/app/**/*.rb"].sort.each do |path|
  tree = Prism.parse_file(path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && n.name==:on && n.receiver&.slice=="Vote"
      args = n.arguments.arguments.first.elements.to_h { |arg| [arg.key.unescaped,arg.value.slice] }
      raise unless (args.keys & %w[story comment]).one? && %w[-1 0 1].include?(args["vote"])
      sites << {path:,pin:Digest::SHA256.file(path).hexdigest,offset:n.location.start_offset,args:}
    end
    false
  end
end
raise unless sites.size==7 && Digest::SHA256.file("#{root}/app/models/vote.rb").hexdigest=="b23304fcfdc2b7eda975c7d1fca8a51ee234b3d0d5f8d0294284d50f3600ab77"
vote,comment,story = %w[vote comment story].map { |name| File.read("tmp/pre-vote149/#{name}.rbs") }
rules = {story:%w[standard_dispatch stable_notice],comment:%w[standard_dispatch standard_active_job],inputs:%w[closed_vote_calls exclusive_target authenticated_actor stable_lookup],hash:%w[standard_projection ordinary_enumeration stable_columns]}
ok = rules.transform_values { |ds| !held.intersect?(ds) }
st = "(::Array[::ModNotification] | nil)"
ct = "(::HotspotIndexJob | false | nil)"
story.sub!(/(def update_score_and_recalculate!: .* -> ).*$/) { $1+st } if ok[:story]
comment.sub!(/(def update_score_and_recalculate!: .* -> ).*$/) { $1+ct } if ok[:comment]
if ok[:inputs]
  args = "vote: ::Integer, user: ::User, ?reason: untyped"
  branches = ["(#{args}, story: ::Story, update_counters: false) -> nil",
    "(#{args}, story: ::Story) -> #{ok[:story] ? st : 'untyped'}",
    "(#{args}, comment: ::Comment) -> #{ok[:comment] ? ct : 'untyped'}"]
  vote.sub!(/^  def self.on: .*$/) { "  def self.on: "+branches.join("\n             | ") } or raise
end
if ok[:hash]
  vote.sub!(/(def self.comment_vote_summaries: .* -> )untyped$/) { $1+"::Hash[::Integer?, ::Array[::Vote]]" } or raise
  vote.gsub!(/(def self\.(\w*votes_by_user\w*): .* -> )::Hash\[untyped, untyped\]$/) do
    $1+"::Hash[::Integer#{($2.start_with?('comment') ? '?' : '')}, { vote: ::Integer, reason: ::String }]"
  end
end
%w[vote comment story].zip([vote,comment,story]).each { |key,t| File.write("#{root}/sig/sigfactory/#{key}.rbs",t) }
File.write("#{root}/vote149-proof.json",JSON.pretty_generate({rules:,held:,ok:,sites:}))
