require "stringio"
require "rbs"
def catalog(root)
  result={}
  Dir.glob("#{root}/sig/**/*.rbs").sort.each do |path|
    RBS::Parser.parse_signature(File.read(path)).last.each do |decl|
      next unless decl.respond_to?(:members) && !RBS::AST::Declarations::Interface.eql?(decl.class)
      decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
        key=decl.name.to_s+(m.kind==:singleton ? "." : "#")+m.name.to_s
        links=m.annotations.map(&:string).grep(/^forwards_to: /)
        next if links.empty? && m.kind!=:singleton
        raise key if result.key?(key) || links.size>1
        result[key]=[path,m,links.first&.delete_prefix("forwards_to: ")]
      end
    end
  end
  result
end
require_relative "mint_replay"
require "rubygems/package"
require "zlib"
require "fileutils"
require "open3"
root,tgz,out=ARGV
rows=JSON.parse(pin("#{root}/decoded.json","0d5ccf656da47d532d0960246366d818f799005264470e186ba68a0797f41434"))
pin("#{root}/certificate.json","46e0f38b48481a0f2011a7229d42da7d06518240a980507d33196ddc40c1ea10")
source=pin(tgz,"f487800626dbe44ce2ef7fc7e16cb7148ab5a082a524b5384e71d56510da204d")
DATA.each_line{|l|sha,path=l.split;pin("#{ARGV.fetch(3)}/#{path}",sha)}
Dir.mkdir(out)
Gem::Package::TarReader.new(Zlib::GzipReader.new(StringIO.new(source))) do |tar|
  tar.each do |e|
    next unless e.file? && e.full_name.end_with?(".rbs")
    path=e.full_name.delete_prefix("sig/sigfactory/")
    raise if path.include?("..") || path.start_with?("/")
    dest="#{out}/before/sig/#{path}"
    FileUtils.mkdir_p(File.dirname(dest))
    File.write(dest,e.read)
  end
end
original=catalog("#{out}/before")
idx=catalog(root)
eligible=rows.filter_map{|r|o,s,n=r["key"];o+"."+n if s=="true"}.uniq
sites={"::Session::ActiveRecord_Associations_CollectionProxy#start!"=>[868,869,870],
       "::Oauth::AccessToken::ActiveRecord_Relation#find_active_by_raw_token"=>[148,463,464],
       "::Oauth::Client::ActiveRecord_Relation#connected_user_counts"=>[553]}
edits=Hash.new{|h,k|h[k]=[]}
audit=idx.filter_map do |key,(path,m,l)|
  next unless l
  next [key,:outside] unless idx[l]
  n=idx.fetch(l)[1]
  raise unless m.overloads.one? && n.overloads.one?
  a,b=[m,n].map{|x|x.overloads.first.method_type}
  next [key,:same] if a==b
  next [key,:external] unless eligible.include?(l)
  old=original.fetch(l)[1]
  raise key unless old.overloads.one? && old.overloads.first.method_type==a &&
    original.fetch(key)[2]==l && a.block==b.block && m.kind==:instance && n.kind==:singleton && m.name==n.name
  next [key,:held,l] unless sites.key?(key)
  edits[path]<<[a.location.start_pos,a.location.end_pos,b.to_s]
  [key,:observed,l,sites.fetch(key)]
end
p audit.map{|a|a[1]}.tally
raise unless audit.size==190 && edits.values.sum(&:size)==sites.size
File.write("#{out}/audit.json",JSON.pretty_generate(audit))
FileUtils.cp_r("#{root}/sig",out)
FileUtils.cp("#{root}/certificate.json",out)
edits.each do |path,list|
  text=File.read(path)
  list.sort.reverse_each{|lo,hi,s|text[lo...hi]=s}
  File.write(path.sub(root,out),text)
end
loader=RBS::EnvironmentLoader.new
loader.add(path:Pathname("#{out}/sig"))
env=RBS::Environment.from_loader(loader).resolve_type_names
builder=RBS::DefinitionBuilder.new(env:env)
names=env.class_decls.keys.to_h{|name|[name.to_s,name]}
cert=audit.filter_map do |key,status,l,deps|
  next unless status==:observed
  owner,name=key.split("#")
  model,method=l.split(".")
  raise unless method==name && deps.all?{|i|!rows.fetch(i-2).fetch("type").include?("untyped")}
  a=builder.build_instance(names.fetch(owner)).methods.fetch(name.to_sym)
  b=builder.build_singleton(names.fetch(model)).methods.fetch(name.to_sym)
  raise unless a.public? && b.public? && a.defined_in.to_s==owner && b.defined_in.to_s==model
  [b,a].map{|m|{key:JSON.generate([key,l,deps]),visibility:m.accessibility,branches:m.method_types.map(&:to_s)}}
end
path="#{out}/proxy.json"
File.write(path,JSON.generate(cert.transpose))
log,ok=Open3.capture2e("lean","--run",File.join(__dir__,"Whole.lean"),path)
raise log unless ok.success? && !log.include?("sorryAx") && JSON.parse(log.lines.last)
__END__
49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755  app/controllers/concerns/authentication.rb
49126ec788f436f6dc1939bab2d4787e0eb0f5ed8d691296c018ba08e837d250  app/controllers/concerns/authentication/token_lookup.rb
acf9116045df3616b3f1ecd6f67865f52cefbcdcf662868f27bcc0886429b641  app/controllers/accounts/outside_apps_controller.rb
9660a913d5613309608e2422d7acc387efceee285faa39326c1ffb96c341eb46  test/channels/application_cable/connection_test.rb
32b22104212d2ef239af7c9f77ecbd77bda22505e9b2c5a57ed6c1ee25895fc3  app/models/user.rb
030b372dd294692280946880335a43f58f82a420d5589aa9d7dbb40519185ba2  app/models/session.rb
697ecc13510dd867ae9247b3938ec21c1856dd0f4b752e1bdbb4ad6f3a275aef  app/models/oauth/access_token.rb
7772d76ebeeee0dffe2d6d50fd65b7631d036d09d9d75c8da7fd5e003f1ad890  app/models/oauth/client.rb
