require "action_controller"
require "digest"
require "json"
require "open3"
def load_input(path,digest)
  raise path unless Digest::SHA256.file(path).hexdigest==digest
  JSON.load_file(path)
end
app,inventory,facts,plan,source,out,rails = ARGV
files = load_input(inventory,"3ff23e6a78b6c2716e61e3ae39b339ba16090092e39584dbc8147ba232c0d781")["sources"]
views = load_input(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")["views"].to_h{|v|[v["owner"],v]}
hosts,providers,pairs,requests = load_input(plan,"a94a0137b9f8c9b3e61008ac63e5de8982f02a21e9053be9a04a6e2227d3a6f1").values_at("hosts","providers","pool","requests")
expected = load_input(source,"8b0780a8fa8b97d6b3cb0b090d0a89f7fa1b92f07b847799200b3440965594a7")["result"].select{|r|r["group"]=="one_visible"}
raise unless requests.map(&:first)==expected.map{|r|r["key"]}
queries = requests.zip(expected).map do |(_,_,refs),r|
  {methodId:providers.index(r["provider"]),hosts:r["contexts"].map{|c|hosts.index(c.first)},refs:}
end

module Books; end
modules = {}
files.each do |path,sha|
  next unless path.start_with?("app/helpers/")
  file = File.expand_path(path,app)
  raise unless Digest::SHA256.file(file).hexdigest==sha
  name = path.delete_prefix("app/helpers/").delete_suffix(".rb").camelize
  next unless hosts.any?{|h|views.fetch(h)["helpers"].include?(name)}
  require file
  modules[name] = Object.const_get(name)
end
if rails
  require "action_view"
  {
    "#{rails}/actiontext/app/helpers/action_text/tag_helper.rb"=>"e6715b1f0d75c6cedbacc9fbe58136f668763905013e7aae8998d41def375aa1",
    "#{app}/lib/rails_ext/action_text_tag_helper.rb"=>"9b839bbd4f288e7beb9232d1239cf555600a70b46f6238a6555df6f4b1d53f7b"
  }.each do |file,sha|
    raise file unless Digest::SHA256.file(file).hexdigest==sha
    require File.expand_path(file)
  end
  modules["ActionText::TagHelper"] = ActionText::TagHelper
end
controllers = {}
classes = hosts.to_h do |h|
  names = views.fetch(h)["helpers"].select{|n|modules.key?(n)}
  controller = Class.new(ActionController::Base)
  controllers[h] = controller
  names.reverse_each{|name|controller.helper(modules.fetch(name))}
  klass = controller.view_context_class
  raise unless klass.ancestors.filter_map{|a|modules.key(a)}==names
  [h,klass]
end
references = providers.to_h do |p|
  owner,name = p.delete_prefix("::").split("#")
  ref = modules[owner]&.public_instance_method(name)
  raise if ref && ref.owner!=modules[owner]
  [p,ref]
end
Dir.mkdir(out)
if rails && ENV["CHECK_ORIGIN"]=="1"
  require_relative "source_lookup"
  source_lookup(app,rails,out,providers,modules,classes,pairs,queries,hosts)
  if ENV["CHECK_SNAPSHOT"]=="1"
    require_relative "snapshot_replay"
    snapshot_replay(out,controllers,hosts,pairs,queries,providers,facts,"#{out}/profiles.json")
  end
end
[:local,:shadow].each do |stage|
  classes.fetch(hosts.first).prepend(Module.new { def arrangement_actions = nil }) if stage==:shadow
  pool = pairs.map do |h,p|
    klass = classes.fetch(h)
    ref = references.fetch(p)
    row = {host:hosts.index(h),publicLookup:false,effective:nil}
    if ref
      row[:publicLookup] = klass.public_method_defined?(ref.name)
      current = begin
        klass.instance_method(ref.name)
      rescue NameError
        nil
      end
      row[:effective] = current && (current.owner.equal?(ref.owner) && current==ref ? 1 : 2)
    end
    {methodId:providers.index(p),row:}
  end
  path = "#{out}/#{stage}.json"
  File.write(path,JSON.generate([pool,queries]))
  log,ok = Open3.capture2e("lean","--run","#{__dir__}/HostPool.lean",path)
  raise log unless ok.success?
  mask = JSON.parse(log.lines.last)
  raise unless mask.size==483
  kept = expected.zip(mask).select{|r,yes|yes}.map(&:first)
  p [stage,pool.count{|e|e[:row][:effective]==1},kept.size,kept.sum{|r|r["after"]}]
  File.write("#{out}/#{stage}.keys",JSON.generate(kept.map{|r|r["key"]}))
end
