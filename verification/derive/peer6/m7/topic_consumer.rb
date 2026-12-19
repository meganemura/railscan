require_relative "topic_take"
out=ARGV.fetch(2)
before,after=JSON.parse(File.read("#{out}/probe.json")).last.fetch(0)
old,fresh=[before,after].map do |row|
  "class Topic\n  def take: #{row.last.fetch(0)}\n  def destroy!: () -> Topic\n  def update_cached_columns: () -> (Array[String] | nil)\nend\n"
end
api=<<~RBS
  class Story
  end
  class Probe
    def self.selected: () -> Story
    def self.direct: () -> Story
    def self.check: (Integer) -> nil
  end
RBS
body=<<~RUBY
  t = Topic.new
  left = t.take(Probe.selected, "merge")
  left.destroy!
  left.update_cached_columns
  t.take(Probe.direct, "direct").destroy!
  Probe.check(left)
RUBY
table = {}
{"baseline"=>old,"closed"=>fresh}.each do |mode,sig|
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
  p [mode,a,b]
end
File.write("#{out}/consumers.json",JSON.generate(table))
{"baseline"=>[3,4,5,6],"closed"=>[6]}.each do |mode,lines|
  pair=table.fetch(mode).take(2)
  raise unless pair.all? { |xs| xs==lines.map { |n| [n,"error"] } }
end
def sites(data)
  data.last.select { |c| c.fetch("method_name")=="take" }.map do |c|
    status,targets,result=c.fetch_values("kind","method_decls","return_type")
    arms=case c.fetch("start").fetch_values("line","column")
         when [2,7] then [%w[requirePresent unchanged],%w[requirePresent nonNil]]
         when [5,0] then [[]]
         else raise
         end
    {status:status,targets:targets,result:result,arms:arms}
  end
end
selected,direct=sites(table.fetch("baseline"))
controls=[selected.merge(status:"error"),selected.merge(targets:["::Topic#take","::Other#take"]),
          selected.merge(arms:[]),selected.merge(arms:[%w[requirePresent unknown],%w[requirePresent]]),
          selected.merge(arms:[%w[unknown requirePresent]]),*sites(table.fetch("closed"))]
file="#{out}/sites.json"
File.write(file,JSON.generate([selected,direct]+controls))
log,status=Open3.capture2e("lean","--run","#{__dir__}/TopicTake.lean",file)
puts log
raise unless status.success? && JSON.parse(log.lines.last)==[true,false,false,false,false,false,true,false,false]
