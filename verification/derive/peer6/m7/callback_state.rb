require_relative "forward_catalog"
require "prism"
app,facts,ledger,out = ARGV
base = JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
slots = JSON.parse(pin(ledger,"b831ff4031ef0db369d221b00673c398f9aa9ad4439e1bd6fd2526f0858cef3b"))
sources = {
  "::SetBookLeaf"=>["concerns/set_book_leaf","2e6fd583bc96760cbc69520295c5961bbd7889206b8a031413311ce8b4d61cd6",887],
  "::BookScoped"=>["concerns/book_scoped","dc1aeca174100c0bd9ebbe2cedc7362769d8eb7d0e470fe433e2ec88ddeff8a2",181],
  "::BooksController"=>["books_controller","cf9ba3fa0f8c1f3000b8085787dfa10b86f9edefcc7716db76b6817aee74ceba",210]
}
sources.each do |owner,(path,sha,line)|
  parse = Prism.parse(pin("#{app}/app/controllers/#{path}.rb",sha))
  raise unless parse.success?
  defs = parse.value.statements.body.first.body.body.grep(Prism::DefNode)
  names = owner=="::SetBookLeaf" ? %w[book leaf] : ["book"]
  names.each_with_index do |field,i|
    slots_for = slots.select{|s|s["line"]==line+i}
    raise unless slots_for.one? && slots_for.first["key"]==[owner,"false","set_"+field,"return"] &&
      slots_for.first["decoded"]=="::"+field.capitalize && slots_for.first["status"]=="fill"
    d = defs.select{|m|m.name.to_s=="set_"+field}
    raise unless d.one? && d.first.body.body.one?
    assign = d.first.body.body.first
    raise unless Prism::InstanceVariableWriteNode===assign && assign.name.to_s=="@"+field &&
      Prism::CallNode===assign.value && assign.value.name==:find
  end
end
templates = base["templates"].to_h{|t|[t["path"],t]}
controllers = base["controllers"].to_h{|c|[c["name"],c]}
requests = {}
templates.each do |path,t|
  next unless path.match?(%r{^app/views/(leafables/show\.html|leaves/_header\.html|(?:pages|pictures|sections)/edit\.html|books/show\.html|books/manifests/show\.json)\.})
  roots = [path]
  roots.each{|p|Array(templates.fetch(p)["rendered_by"]).each{|q|roots<<q unless roots.include?(q)}}
  actions = roots.flat_map{|p|templates.fetch(p)["default_render"]}.uniq
  raise if actions.empty?
  requests[path] = actions.map do |target|
    owner,action = target.split("#")
    provider = case owner
    when "::BooksController" then owner
    when "::Books::ManifestsController" then "::BookScoped"
    when "::PagesController","::PicturesController","::SectionsController","::LeafablesController" then "::SetBookLeaf"
    else raise owner
    end
    callbacks = controllers.fetch(owner)["callbacks"]
    ops = callbacks.filter_map do |cb|
      next unless %w[set_book set_leaf].include?(cb["method"])
      next if (cb["only"] && !cb["only"].include?(action)) || cb["except"].include?(action)
      raise if cb["conditional"]
      cb["method"].delete_prefix("set_")
    end
    raise unless ops==(provider=="::SetBookLeaf" ? %w[book leaf] : ["book"])
    {target:,provider:,ops:ops+["preserve"],callbacks:,line:sources.fetch(provider).last}
  end
end
raise unless requests.size==7
Dir.mkdir(out)
plans = requests.values.flatten.map{|r|r[:ops]}
file = "#{out}/ops.json"
File.write(file,JSON.generate(plans+[%w[leaf book],%w[book leaf unknown],%w[book unknown leaf]]))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/CallbackState.lean",file)
raise log unless ok.success?
states = JSON.parse(log.lines.last)
raise if states.pop(3).any?{|x|x["leaf"]}
requests.each_value{|rs|rs.each{|r|r[:state]=states.shift}}
raise unless states.empty?
File.write("#{out}/states.json",JSON.generate(requests))
p [requests.size,plans.size,requests.values.flatten.count{|r|r[:state]["leaf"]}]
