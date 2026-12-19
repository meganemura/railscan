require_relative "forward_catalog"
root = ARGV.fetch(0)
guards = JSON.parse(pin("#{root}/guards.json","51e98316f9da7d5853aa27035eff2d6876f984b06093a27630969cca21ab3b8e"))
domains = [:method,:scroll].zip(guards.take(2).map{|g|g["allowed"].map(&:to_sym)}).to_h
methods = {turbo_refresh_method_tag: [:method],turbo_refresh_scroll_tag: [:scroll],turbo_refreshes_with: domains.keys}
def check_type(type,allowed)
  RBS::Types::Union===type && type.types.all?{|t|RBS::Types::Literal===t && Symbol===t.literal} &&
    type.types.map(&:literal).sort==allowed.sort
end
b,_ = builder(root)
read = []
b.env.interface_decls.keys.each do |iface|
  next unless iface.to_s.end_with?("::_View")
  methods.each do |name,args|
    m = b.build_interface(iface).methods[name]
    next unless m
    raise unless m.method_types.one? && m.defined_in==iface && m.accessibility==:public
    t = m.method_types.first.type
    raise unless t.required_positionals.empty? && t.trailing_positionals.empty? && !t.rest_positionals &&
      t.required_keywords.empty? && !t.rest_keywords
    if args.size==1
      raise unless t.optional_keywords.empty? && t.optional_positionals.map(&:name)==args &&
        t.return_type.to_s=="::ActiveSupport::SafeBuffer"
      params = {args.first=>t.optional_positionals.first}
    else
      raise unless t.optional_positionals.empty? && t.optional_keywords.keys==args && t.return_type.to_s=="nil"
      params = t.optional_keywords
    end
    params.each do |k,p|
      raise unless check_type(p.type,domains.fetch(k)) && !check_type(p.type,domains.fetch(k)+[:unexpected])
      read << [iface.to_s,name,k,p.type.types.map(&:literal)]
    end
  end
end
raise unless read.size==60 && read.group_by(&:first).size==15
File.write("#{root}/domains.json",JSON.generate(read.sort))
