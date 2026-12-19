load File.join(__dir__,"route265.rb")
root=ARGV.fetch(0)
sources=Inputs238.read(root,"verify230").first
file="app/controllers/concerns/story_finder.rb"
d=Prism.parse(sources.fetch(file)).value.breadth_first_search{|n|Prism::DefNode===n && n.name==:find_story!}
Capture264.class_eval(d.slice,file,d.location.start_line)
[Mod::StoriesController,SuggestionsController].each do |host|
  source=sources.fetch("app/controllers/#{host.controller_path}_controller.rb")
  line=source.lines.grep(/^  before_action :find_story!/)
  raise unless line.one?
  host.before_action do
    @reads=0
    @clear_at=request.get_header("probe.clear")
    @user=User265.new
  end
  host.class_eval(line.first)
end
counts=Hash.new(0)
JSON.parse(File.read("#{root}/route264.json"))["out"].each do |row|
  slug,action,_,story_id=row["actual"].first
  next unless %w[mod/stories suggestions].include?(slug)
  clazz=slug.camelize.concat("Controller").constantize
  clazz.define_method(action){render plain:@story.class.name}
  [nil,2].product([false,true]).each do |clear,override|
    url=row["url"].sub("abc123","7")+(override ? "?id[]=7&story_id=z" : "?id[]=7")
    env=Rack::MockRequest.env_for(url,method:row["verb"])
    env["probe.clear"]=clear
    result=begin
      code,_,body=Router264.call(env)
      text=+""
      body.each{|s|text<<s}
      body.close if body.respond_to?(:close)
      raise code.inspect unless code==200
      text
    rescue NoMethodError=>e
      raise unless e.receiver.is_a?(Array) && e.name==:id
      "array blocked"
    rescue ActiveRecord::RecordNotFound
      "missing"
    end
    expected=if story_id
      clear ? "Array" : "array blocked"
    else
      clear && !override ? "missing" : "Story"
    end
    raise [row,result,expected].inspect unless result==expected
    counts[result]+=1
  end
end
p counts
