require_relative "forward_catalog"
app,base,out=ARGV
FileUtils.mkdir_p(out)
source=pin("#{app}/app/models/vote.rb","b23304fcfdc2b7eda975c7d1fca8a51ee234b3d0d5f8d0294284d50f3600ab77")
full=pin(base,"7c8dc7e2b21ee8cb0719b6a2cc4f7f9c9d5b7cd04de0f39ab2e085abc31fcf89")
log,status=Open3.capture2e("lean","--run","#{__dir__}/VoteDispatch.lean")
raise log unless status.success?
arms=log.lines.grep(/^\(/).map(&:chomp)
raise unless arms.size==5
make=->(lines) { "class ::Vote\n  def self.on: "+lines.join("\n    | ")+"\nend\n" }
old=make.call([arms.last])
fresh=make.call(arms)
raise unless full.scan(old).one?
path="#{out}/candidate.rbs"
File.write(path,full.sub(old,fresh))
def inventory(src)
  RBS::Parser.parse_signature(src).last.flat_map do |d|
    next [] unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).map { |m| [d.name.to_s,m.kind,m.name,m.visibility,branches(m)] }
  end
end
before=inventory(full)
after=inventory(File.read(path))
diff=before.zip(after).reject { |l,r| l==r }
raise unless before.size==after.size && diff.one?
p diff.first.last
api=<<~RBS
  class Story
  end
  class User
  end
  class Comment
  end
  class HotspotIndexJob
  end
  class ModNotification
  end
  class Probe
    def self.comment: () -> Comment?
    def self.story: () -> Story?
    def self.n: (nil) -> nil
    def self.c: (nil | HotspotIndexJob | false) -> nil
    def self.s: (nil | Array[ModNotification]) -> nil
    def self.w: (nil | Array[ModNotification] | HotspotIndexJob | false) -> nil
    def self.bad: (String) -> nil
  end
RBS
samples=["story: Story.new, update_counters: false","comment: Comment.new",
 "story: Story.new","comment: Probe.comment","story: Probe.story",
 "comment: Probe.comment, story: Probe.story","story: Story.new, comment: Comment.new",
 "comment: Comment.new, update_counters: false","story: 'bad'"]
body=samples.product(%w[n c s w bad]).map { |args,k| "Probe.#{k}(Vote.on(vote: 1, user: User.new, #{args}))\n" }.join
table = {}
{"baseline"=>old,"overloads"=>fresh}.each do |mode,sig|
  path = "#{out}/#{mode}"
  FileUtils.mkdir_p("#{path}/sig")
  File.write("#{path}/sig/test.rbs",sig+api)
  File.write("#{path}/Steepfile","target :sample do\n signature 'sig'\n check 'case.rb'\nend\n")
  File.write("#{path}/case.rb",body)
  log,status = Open3.capture2e("steep","check","-j","1",chdir:path)
  File.write("#{path}/log",log)
  raise log unless status.exitstatus == 1 && !log.match?(/^sig\//)
  a = log.scan(/^case\.rb:(\d+):\d+: \[(\w+)\]/).map { |n,s| [n.to_i,s] }
  raw,status = Open3.capture2("scarp","check","--jobs=1","--format=json","--calls",chdir:path)
  files = JSON.parse(raw).fetch("files")
  f = files.find { |x| x["path"] == "case.rb" }
  raise unless status.exitstatus == 1 && f["status"] == "typed" && f["unchecked"] == [] &&
    (files-[f]).all? { |x| x.fetch("diagnostics",[]).empty? }
  b = f["diagnostics"].map { |x| [x["start"]["line"],x["severity"]] }
  table[mode] = [a,b,f["calls"]]
  p [mode,a.map(&:first),a.sort==b.sort]
end
File.write("#{out}/consumers.json",JSON.generate(table))
raise unless diff.first.first.take(4)==["::Vote",:singleton,:on,nil] &&
             diff.first.last.take(4)==diff.first.first.take(4) &&
             diff.first.last.last.last==diff.first.first.last.first
good=[1,2,3,4,7,9,13,14,17,19,23,24,29,32,34,36,37,38,39]
table.each do |mode,(a,b,_)|
  raise unless a.sort==b.sort
  expected=mode=="baseline" ? (4..40).step(5).to_a : good
  raise unless (1..45).to_a-a.map(&:first)==expected
end
deps=before.select { |owner,kind,name,*| %w[::Story ::Comment].include?(owner) && kind==:instance && name==:update_score_and_recalculate! }
raise unless deps.size==2
p deps
raise unless deps.sort==[
  ["::Comment",:instance,:update_score_and_recalculate!,nil,["() -> (::HotspotIndexJob | false | nil)"]],
  ["::Story",:instance,:update_score_and_recalculate!,nil,["() -> (::Array[::ModNotification] | nil)"]]]
