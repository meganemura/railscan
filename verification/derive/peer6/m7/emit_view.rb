def emit_view(base,out,views,parent,api,sources)
  Dir.mkdir(out)
  FileUtils.cp_r("#{base}/.",out)
  rows=[]
  Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
    s=File.read(path)
    edits=[]
    RBS::Parser.parse_signature(s).last.grep(RBS::AST::Declarations::Interface).each do |d|
      iface=d.name.to_s
      next unless iface.end_with?("::_View")
      owner=iface.delete_prefix("::").delete_suffix("::_View")
      parents=views.select{|v|v["helpers"].include?(owner)}
      d.members.each do |m|
        name=m.name.to_s
        next unless api.key?(name)
        provider,sha=sources.fetch(name)
        active=parents.map do |v|
          if provider.start_with?("controller:")
            v["helper_methods"].any?{|x|x["name"]==name && x["visibility"]=="public" && !x["singleton"]}
          else
            v["helpers"].include?(provider)
          end
        end
        ret=m.overloads.first.method_type.type.return_type
        raise name unless ret.to_s=="untyped" && m.overloads.one?
        ready=!parents.empty? && active.all?
        result=api.fetch(name)
        loc=ret.location
        edits<<[loc.start_pos,loc.end_pos,result] if ready
        extra=provider.start_with?("controller:","ActionText::") ? "ordinary ActionText content and sanitizer, String or absent request headers, " : ""
        extra="standard request policy and nonce contracts, Boolean protection and session flags, String token, " if provider.start_with?("controller:ActionController::")
        extra="standard CookieJar, " if provider.end_with?("::Cookies")
        extra="fresh session and closed flash writes, " if provider.end_with?("::Flash")
        rows<<{iface:,method:name,key:"::#{provider}##{name}",sha:,active:,parents:parents.map{|v|v["owner"]},
          original:branches(m).first,provider:branches(m).first.delete_suffix("untyped")+result,changed:ready,
          requires:extra+"standard dispatch and output buffer, HTML-safe strings are SafeBuffer, no nonlocal block exits"}
      end
    end
    edits.sort.reverse_each{|a,z,t|s[a...z]=t}
    File.write(path,s) unless edits.empty?
  end
  File.write("#{out}/view.json",JSON.generate(parent+rows))
  p [rows.size,rows.count{|x|x[:changed]}]
end
