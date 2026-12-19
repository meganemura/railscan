require_relative "forward_catalog"
require "yaml"
require "active_support/all"
require "active_job"
app,base,rbs,gemroot,out=ARGV
FileUtils.mkdir_p(out)
raise unless ActiveJob::VERSION::STRING=="8.1.4.1"
config = YAML.safe_load(pin("#{app}/config/recurring.yml","b3e0ae5168e484e78a1e8d41ced3f96e30737d25f899d2a869eeb2aa389b34bf"))
root = "#{gemroot}/app/models/solid_queue/recurring_task"
pin("#{root}.rb","0d91200e93aa6b189f8cf688b81728125e712c0509cea16539163b2876206c72")
pin("#{root}/arguments.rb","e86cf6c5c58025aa49d6f7d5f52094fff34dfc254a3b73f7e8aa2352834ec1c5")
module SolidQueue
  class RecurringTask; end
end
load "#{root}/arguments.rb"
coder = SolidQueue::RecurringTask::Arguments
raise unless coder.load(nil)==[] && coder.load(coder.dump(nil))==[] && coder.load(coder.dump([nil]))==[nil]
path="#{base}/plans.json"
pin(path,"e9622d5944584e35cff77db4e671ef7aa44d4f908807d977b9b9ba088accc680")
log,ok = Open3.capture2e({"LEAN_PATH"=>base},"lean","--run","#{__dir__}/RecurringFrame.lean",path)
puts log
raise unless ok.success?
plans=JSON.parse(log.lines.last).to_h
decls=[pin(rbs,"7de0500b8a0345417a0107180144a25c1b2bca9faef1f7c06cc2d3b949254f7b"),
       pin("#{base}/trial0.rbs","7ad0aca52e70a9c4e09196c61f51281c4db615373553782ab1a24dfca8460bde")].flat_map do |code|
  RBS::Parser.parse_signature(code).last.flat_map do |d|
    next [] unless d.respond_to?(:members)
    d.members.grep(RBS::AST::Members::MethodDefinition).filter_map do |m|
      [d.name.to_s,m]
    end
  end
end
def empty_job?(entry)
  entry.keys.sort==%w[class schedule] && String===entry["class"]
end
rows=[]
config.each do |env,entries|
  entries.each do |key,entry|
    next if entry.key?("command") && !entry.key?("class")
    raise unless empty_job?(entry) && !empty_job?(entry.merge("args"=>[nil]))
    owner="::"+entry.fetch("class")
    ds=decls.select { |o,m| o==owner && m.name==:perform && m.kind==:instance }
    raise owner unless ds.one?
    m=ds.first.last
    raise unless m.visibility.nil? && m.overloads.one?
    a=m.overloads.first.method_type
    t=a.type
    raise unless t.required_positionals.empty? && t.trailing_positionals.empty? &&
      t.required_keywords.empty? && !a.block
    result=t.return_type.to_s
    if plans.key?(owner)
      names={"null"=>"nil","success"=>"true","rows"=>"::Array[::Hash[::String, ::Integer]]"}
      raise result unless result==plans[owner].map { |tag| names.fetch(tag) }.join(" | ")
    end
    rows << [env,key,owner,[],result,plans.key?(owner)]
  end
end
raise unless rows.size==9 && rows.count(&:last)==2
p rows
File.write("#{out}/frames.json",JSON.generate(rows))
pin("#{gemroot}/app/jobs/solid_queue/recurring_job.rb","c80a78f01601d1690d801957a0b59cc8d4e72f0a1f66072b9f95f60faa9c7bb3")
pin("#{gemroot}/app/models/solid_queue/job/clearable.rb","f98a9e15a30967800d7de3f537f5e94e3fa2c7604666c7b78b9fab0b45248712")
pin("#{gemroot}/../sitemap_generator-7.1.1/lib/sitemap_generator/interpreter.rb","2858108b1ea25b7890b9703e9bad10893e4bba750a6f004a9765936458f491fb")
def lookup(ds,owner,kind,name)
  candidates=ds.select { |o,m| o==owner && m.kind==kind && m.name==name }
  raise owner unless candidates.one?
  m=candidates.first.last
  raise unless m.overloads.one?
  [m.visibility,m.overloads.first.method_type]
end
calls=[]
config.each do |env,entries|
  entries.each do |key,entry|
    next if empty_job?(entry)
    raise unless entry.keys.sort==%w[command schedule]
    cmd=entry.fetch("command")
    tree=Prism.parse(cmd)
    raise unless tree.success? && tree.value.statements.body.one?
    call=tree.value.statements.body.first
    raise unless Prism::CallNode===call && !call.block
    case cmd
    when 'SitemapGenerator::Interpreter.run(config_file: ENV["CONFIG_FILE"], verbose: false)'
      calls << [env,key,cmd,"::SitemapGenerator::Interpreter","external"]
    when 'SolidQueue::Job.clear_finished_in_batches'
      calls << [env,key,cmd,"nil","external"]
    else
      raise if call.arguments
      recv=call.receiver
      if Prism::ConstantReadNode===recv
        owner="::"+recv.slice
        kind=:singleton
      else
        raise unless recv.slice=='FlaggedCommenters.new("1m")'
        owner="::"+recv.receiver.slice
        vis,a=lookup(decls,owner,:instance,:initialize)
        raise unless vis==:private && a.to_s=="(::String | nil, ?::ActiveSupport::Duration) -> void"
        kind=:instance
      end
      vis,a=lookup(decls,owner,kind,call.name)
      raise unless vis.nil? && a.to_s.start_with?("() -> ")
      calls << [env,key,cmd,a.type.return_type.to_s,kind]
    end
  end
end
raise unless rows.size+calls.size==config.values.sum(&:size)
p calls.group_by(&:last).transform_values(&:size)
File.write("#{out}/commands.json",JSON.generate(calls))
