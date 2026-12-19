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
templates=JSON.parse(File.read(full+"/facts.json")).fetch("templates")
sites=[]
templates.each do |t|
  next unless t["code"]&.match?(/markdown_area|house_toolbar/)
  tree=Prism.parse(t["code"])
  raise unless tree.success?
  q=[tree.value]
  until q.empty?
    n=q.pop
    q.concat(n.compact_child_nodes)
    next unless Prism::CallNode===n && [:markdown_area,:house_toolbar].include?(n.name)
    args=n.arguments.arguments
    if n.name==:markdown_area
      raise unless n.receiver.slice=="form" && args.size==2 && args.first.slice==":body"
      raise unless args.last.elements.map{|a|a.key.slice}==%w[toolbar: required: autofocus: class:]
      raise unless args.last.elements.all?{|a| Prism::StringNode===a.value || Prism::TrueNode===a.value}
    else
      raise unless !n.receiver && args.one? && args.first.elements.one? && Prism::StringNode===args.first.elements.first.value
    end
    sites<<[t["path"],n.location.start_offset,n.name]
  end
end
raise unless sites.map(&:last).sort==[:house_toolbar,:markdown_area]
renders=paths.grep(/erb$/).select { |p| File.read(root+"/"+p).include?("pages/form") }
raise unless renders.sort==%w[app/views/pages/edit.html.erb app/views/pages/new.html.erb]
raise unless sites.any? { |path,_,name| name==:markdown_area && path.end_with?("pages/_form.html.erb") }
file="/action_text/tag_helper.rbs"
src=File.read(base+file)
line=src.lines.grep(/^  def markdown_area:/)
raise unless line.one? && line.first.include?("untyped record") && line.first.include?("**untyped options")
fresh=line.first.dup
fresh.sub!("untyped record","::Page record") if (hold & %w[all model]).empty?
fresh.sub!("**untyped options","**(::String | true) options") if (hold & %w[all keys]).empty?
src.sub!(line.first,fresh)
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+file,src)
File.write(out+".json",JSON.pretty_generate(boot:boot,sites:sites,renders:renders,held:hold,
  requires:{model:"closed new/edit render, Page local and unchanged model in FormBuilder, standard template dispatch",
    keys:"literal forwarding, no data key, no extra callers or injected keywords"},
  verified:false,rename:false))
