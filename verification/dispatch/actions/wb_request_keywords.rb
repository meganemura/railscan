require "json"
require "prism"
require "rbs"
require "digest"
require "fileutils"
root,full,base,out=ARGV
raise if File.exist?(out)
boot=Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot=="b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
raise unless IO.popen(["git","-C",root,"rev-parse","HEAD"], &:read).strip=="45422f2d243e364d9ec69baae28eafca5f330164"
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","*.rb","*.erb")
paths=IO.popen(["git","-C",root,"ls-files","-z","--","*.rb","*.erb"], &:read).split("\0")
raise unless $?.success? && !paths.empty?
hold=ENV.fetch("HOLD","").split(",")
auth=File.read(base+"/authentication.rbs")
raise unless auth.include?("start_new_session_for: (::User user)") && auth.include?("resume_session: (::Session session)")
raise unless File.read(base+"/user.rbs").include?("def sessions: () -> ::Session::ActiveRecord_Associations_CollectionProxy")
sites=[]
paths.each do |path|
  src=File.read(root+"/"+path)
  next unless src.match?(/start!|\bresume\b/)
  raise unless path.end_with?(".rb")
  tree=Prism.parse(src)
  raise unless tree.success?
  q=[tree.value]
  until q.empty?
    n=q.pop
    q.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && [:start!,:resume].include?(n.name)
    a=n.arguments.arguments
    raise unless a.one? && Prism::KeywordHashNode===a.first
    pairs=a.first.elements
    raise unless pairs.map{|p| p.key.slice}==%w[user_agent: ip_address:]
    if path.start_with?("test/")
      raise unless n.name==:start! && n.receiver.slice.end_with?(".sessions") && pairs.all?{|p| Prism::StringNode===p.value}
      source="fixture"
    else
      raise unless n.receiver.slice==(n.name==:resume ? "session" : "user.sessions")
      raise unless pairs.map{|p| p.value.slice}==%w[request.user_agent request.remote_ip]
      source="request"
    end
    sites << [path,n.location.start_offset,n.name,source]
  end
end
raise unless sites.map{|s|s.last(2)}.sort==[[:resume,"request"],[:start!,"fixture"],[:start!,"request"]]
rbs=File.read(base+"/session.rbs")
trace=[]
keys={}
add=lambda do |id,deps|
  head=Digest::SHA256.hexdigest(JSON.generate([boot,id,sites]))
  trace << {head:,needs:deps.map{|x|keys.fetch(x)}}
  keys[id]=head
end
%w[closure proxy fixture instance user_agent ip_address].each{|k| add.call(k,[])}
counts=Hash.new(0)
rbs=rbs.lines.map do |line|
  next line unless line.match?(/def (self\.start!|start!|resume):/)
  start=line.include?("start!")
  raise if line.include?("def start!") && !line.include?("forwards_to: ::Session.start!")
  counts[start]+=1
  {"user_agent"=>"::String?","ip_address"=>"::String"}.each do |key,type|
    deps=["closure",key]+(start ? %w[proxy fixture] : %w[instance])
    id=[start,key]
    add.call(id,deps) unless keys.key?(id)
    next if hold.intersect?(deps)
    raise unless line.sub!("#{key}: untyped","#{key}: #{type}")
  end
  line
end.join
raise unless counts=={true=>3,false=>1}
RBS::Parser.parse_signature(rbs)
FileUtils.cp_r(base,out)
File.write(out+"/session.rbs",rbs)
File.write(out+".trace",JSON.generate(trace))
File.write(out+".json",JSON.pretty_generate({boot:,sites:,hold:,keys:keys.to_a,verified:false,rename:false,
  requires:["closed direct and forwarded callers including fixtures","stable association proxy and Session instance","standard Rack optional string header","ActionDispatch remote_ip normal String"],
  invalidate:"rebuild on source, boot or receiver contract changes; HOLD any prerequisite; trace describes candidate graph before withdrawal"}))
