require_relative "forward_catalog"
require "prism"
app,base,api,out = ARGV
rows = JSON.parse(pin("#{base}/view.json","f65a5fdc75c7b2039e10e485c646c0810fd333a20647dbb4424e16c49a675daa"))
sha = "213180f80524f5beaa63c7250daeaab08dfd465c3858315da89af48aea9a0a17"
pin("#{api}/turbo-rails-2.0.11/app/helpers/turbo/frames_helper.rb",sha)
pin("#{app}/config/routes.rb","c77d3a05fcb43218e8f0aaef3205d1f5c7cf6bbbe0bb3f52f411430515c0b15e")
route = pin("#{base}/sig/_route_helpers.rbs","ae8ec1665fd5f02293fa19aa1fceeb0557f954e6cf4f3c7af3378e30da654b81")
raise unless route.lines.grep(/def book_bookmark_path:/).map(&:strip)==["def book_bookmark_path: (*untyped, **untyped) -> ::String"]
inventory = JSON.parse(pin("#{base}/sites.json","3ff23e6a78b6c2716e61e3ae39b339ba16090092e39584dbc8147ba232c0d781"))
raise unless inventory["sources"].keys==Dir.glob("app/**/*.{erb,rb}",base:app).sort
sites = []
locations = []
inventory["sources"].each do |path,digest|
  pin("#{app}/#{path}",digest).each_line.with_index(1) do |line,no|
    next unless line.match?(/\bturbo_frame_tag\b/)
    raise unless path.end_with?(".erb") && line.scan(/\bturbo_frame_tag\b/).one?
    code = line.match(/<%=\s*(turbo_frame_tag\b.*?)\s*-?%>/)[1].strip
    tree = Prism.parse(code.end_with?(" do") ? code+"; end" : code)
    raise code unless tree.success? && tree.value.statements.body.one?
    call = tree.value.statements.body.first
    raise unless Prism::CallNode===call && !call.receiver && call.name==:turbo_frame_tag
    row = {ids:[],src:nil,target:nil,attrs:false}
    call.arguments.arguments.each do |node|
      case node
      when Prism::KeywordHashNode
        case node.slice
        when 'data: { arrangement_target: "list" }'
          row[:attrs] = true
        when 'src: book_bookmark_path(book), target: "_top"'
          row[:src] = row[:target] = "str"
        else raise code
        end
      when Prism::SymbolNode then row[:ids]<<"sym"
      else
        row[:ids]<<{"@book"=>"book","dom_id(book, :bookmark)"=>"str","dom_id(@book, :bookmark)"=>"str"}.fetch(node.slice)
      end
    end
    sites << row
    locations << [path,no,code]
  end
end
raise unless sites.size==9
Dir.mkdir(out)
File.write("#{out}/locations.json",JSON.generate(locations))
file = "#{out}/frames.json"
File.write(file,JSON.generate(sites+[sites.find{|s|s[:ids].size==2}.merge(ids:%w[sym book]),sites.first.merge(src:"other")]))
log,ok = Open3.capture2e("lean","--run","#{__dir__}/FrameInputs.lean",file)
raise log unless ok.success? && JSON.parse(log.lines.last)==[true]*9+[false,false]
pending = rows.select{|r|r["method"]=="turbo_frame_tag"}.to_h{|r|[r["iface"],r]}
raise unless pending.size==15
FileUtils.cp_r("#{base}/sig",out)
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  bytes = File.read(path)
  edits = []
  RBS::Parser.parse_signature(bytes).last.grep(RBS::AST::Declarations::Interface).each do |d|
    r = pending.delete(d.name.to_s)
    next unless r
    m = d.members.find{|node|node.name==:turbo_frame_tag}
    raise unless r["sha"]==sha && r["active"].any? && r["active"].all? && branches(m)==[r["provider"]]
    target = r["provider"].sub("?src: untyped, ?target: untyped","?src: ::String, ?target: ::String")
    parsed = RBS::Parser.parse_method_type(target)
    raise unless parsed.type.optional_keywords.transform_values{|v|v.type.to_s}=={src:"::String",target:"::String"}
    r["provider"] = parsed.to_s
    r["requires"] = [r["requires"],"only locations.json calls, Book bindings, route, dom_id and url_for contracts"]
    loc = m.overloads.first.method_type.location
    edits << [loc.start_pos,loc.end_pos,target]
  end
  edits.sort.reverse_each{|a,z,t|bytes[a...z]=t}
  File.write(path,bytes) unless edits.empty?
end
raise unless pending.empty?
File.write("#{out}/view.json",JSON.generate(rows))
