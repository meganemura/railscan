require "sigfactory"
require "sigfactory/scarp_project"
require "scarp"
require "tmpdir"
require "fileutils"
require "json"
require "digest"
root,saved,out,proof_file=ARGV
payload=JSON.parse(File.read(proof_file))
raise unless payload["boot"] == Digest::SHA256.file("#{saved}/full/facts.json").hexdigest
proof=payload["proofs"].find { _1["owner"]=="::UsersController" && _1["entry"]=="show" }
raise unless proof && proof["type"]=="User" && proof["sites"].one?
proof["witnesses"].each do |_,pos,sha|
  raise unless Digest::SHA256.file("#{root}/#{pos['path']}").hexdigest==sha
end
path="app/controllers/users_controller.rb"
def measure(dir,path)
  [Sigfactory::Project,Sigfactory::ScarpProject].map do |klass|
    checker=klass.new(dir)
    file=checker.call_files([path]).first
    raise unless checker.failed.empty? && file["calls"]
    diag=file["diagnostics"].map { |d| d.values_at("start","code") }
    calls=file["calls"].map { |c| [c["start"],c["method_name"],c["method_decls"],c["return_type"]] }
    {diag:,calls:}
  end
end
Dir.mktmpdir do |dir|
  FileUtils.mkdir_p("#{dir}/app")
  FileUtils.cp_r("#{root}/app/controllers","#{dir}/app")
  FileUtils.cp_r("#{saved}/full/sig",dir)
  libs=JSON.parse(File.read("#{saved}/full/facts.json")).dig("libraries","loaded")
  File.write("#{dir}/Steepfile","target :probe do\n  library "+libs.map(&:inspect).join(", ")+"\n  signature 'sig'\n  check 'app/controllers'\nend\n")
  before=measure(dir,path)
  sig="#{dir}/sig/sigfactory/mod_activity.rbs"
  txt=File.read(sig)
  raise unless txt.sub!("def self.user: (*untyped, **untyped)","def self.user: (::User)")
  File.write(sig,txt)
  plain=measure(dir,path)
  app="#{dir}/#{path}"
  src=File.binread(app)
  line,site,pos=proof["sites"].first
  raise unless site=="ModActivity.user(@showing_user)" && src[pos-site.bytesize+1,site.bytesize]==site
  src.insert(pos," || raise")
  File.write(app,src)
  view=measure(dir,path)
  File.write(out,JSON.pretty_generate({before:,plain:,view:}))
  before.zip(plain,view).each do |b,m,v|
    raise unless b[:diag].tally==v[:diag].tally && (m[:diag]-b[:diag])==[[{"line"=>line,"column"=>41},"Ruby::ArgumentTypeMismatch"]]
    added=v[:calls]-b[:calls]
    raise unless added.one? && added.first[1]=="raise" && (b[:calls]+added).tally==v[:calls].tally
    p [b[:diag].size,m[:diag].size,v[:diag].size,m[:diag]-b[:diag],v[:diag]-b[:diag]]
    p v[:calls].select { _1[0]["line"]==20 }
  end
end
