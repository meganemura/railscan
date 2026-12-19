require_relative "lookup_snapshot"
require "prism"
require "json"
require "open3"
def profile(path,owner,name)
  tree = Prism.parse_file(path)
  raise path unless tree.success?
  nodes = []
  walk = lambda do |n,path|
    case n
    when Prism::ClassNode, Prism::ModuleNode
      part = n.constant_path.slice
      inner = part.start_with?("::") ? part.delete_prefix("::") : [path,part].compact.join("::")
      walk.call(n.body,inner) if n.body
    when Prism::SingletonClassNode then next
    when Prism::DefNode then nodes << n if path==owner
    else n.compact_child_nodes.each{|child|walk.call(child,path)}
    end
  end
  walk.call(tree.value,nil)
  original = name=="rich_text_area_tag" ? "rich_textarea_tag" : name
  defs = nodes.grep(Prism::DefNode).select{|n|!n.receiver && n.name.to_s==original}
  raise [path,owner,name].inspect unless defs.one?
  [owner,name,original,Digest::SHA256.file(path).hexdigest,defs.first.location.start_line]
end
def source_lookup(app,rails,out,providers,modules,classes,pairs,queries,hosts)
  profiles = providers.to_h do |p|
    owner,name = p.delete_prefix("::").split("#")
    file = if owner=="ActionText::TagHelper"
      if %w[rich_text_area_tag rich_textarea_tag].include?(name)
        "#{rails}/actiontext/app/helpers/action_text/tag_helper.rb"
      else
        "#{app}/lib/rails_ext/action_text_tag_helper.rb"
      end
    else
      "#{app}/app/helpers/#{owner.underscore}.rb"
    end
    [p,profile(file,owner,name)]
  end
  references = profiles.to_h do |p,(owner,name,*)|
    ref,origin = LookupSnapshot.identify(modules.fetch(owner),name)
    raise [p,origin,profiles[p]].inspect unless profiles.fetch(p)==origin
    [p,ref]
  end
  File.write("#{out}/profiles.json",JSON.generate(profiles))
  require_relative "host_exits"
  host_exits(out,profiles,references)
  fields = %i[owner name original digest line]
  expected = providers.map{|p|fields.zip(profiles.fetch(p)).to_h}
  [:checked,:renamed,:digest,:line,:owner,:alias,:missing].each do |kind|
    observations = []
    pool = pairs.map do |host,p|
      origin = profiles.fetch(p).dup
      if p=="::ActionText::TagHelper#rich_text_area_tag"
        case kind
        when :renamed then origin[1] = "different"
        when :digest then origin[3] = "0"*64
        when :line then origin[4] += 1
        when :owner then origin[0] = "Other"
        when :alias then origin[2] = origin[1]
        end
      end
      ref = references.fetch(p)
      klass = classes.fetch(host)
      visible = klass.public_method_defined?(ref.name)
      member = klass.instance_method(ref.name)
      matched = member.owner.equal?(ref.owner) && member==ref
      parsed = LookupSnapshot.identify(klass.instance_method(ref.name).owner,ref.name)
      observed = parsed && fields.zip(parsed.last).to_h
      request = {methodId:providers.index(p),row:{host:hosts.index(host),publicLookup:visible,effective:matched ? 1 : nil}}
      absent = kind==:missing && p=="::ActionText::TagHelper#rich_text_area_tag"
      observations << {entry:request,source:absent ? nil : observed}
      status = absent ? "missing" : LookupSnapshot.compare(klass,ref.name,ref,origin)
      {methodId:providers.index(p),row:{host:hosts.index(host),publicLookup:status=="match",
        effective:status=="match" ? 1 : nil}}
    end
    file = "#{out}/#{kind}.json"
    File.write(file,JSON.generate([pool,queries]))
    log,ok = Open3.capture2e("lean","--run","#{__dir__}/HostPool.lean",file)
    raise log unless ok.success?
    mask = JSON.parse(log.lines.last)
    raise unless mask==queries.map{|q|kind==:checked || providers.fetch(q[:methodId])!="::ActionText::TagHelper#rich_text_area_tag"}
    given = expected.map(&:dup)
    index = providers.index("::ActionText::TagHelper#rich_text_area_tag")
    case kind
    when :renamed then given[index][:name] = "different"
    when :digest then given[index][:digest] = "0"*64
    when :line then given[index][:line] += 1
    when :owner then given[index][:owner] = "Other"
    when :alias then given[index][:original] = given[index][:name]
    end
    path = "#{out}/#{kind}.origin"
    File.write(path,JSON.generate([given,[observations,queries]]))
    result,ok = Open3.capture2e("lean","--run","#{__dir__}/OriginPool.lean",path)
    raise result[0,320] unless ok.success? && JSON.parse(result.lines.last)==mask
    p [kind,mask.count(true)]
  end
end
