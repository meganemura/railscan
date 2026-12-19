require_relative "forward_catalog"
facts,app,api,out=ARGV
f=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))
pin("#{out}/init.rb","23c65bdc486817e7538b0343831f675b64acd10a333b53cc1a0de0bd65ef4d97")
load File.expand_path("#{out}/init.rb")
raise unless f.fetch_values("types_from_bodies","check_templates","check_tests")==[true,true,false]
libs=f.fetch("libraries").fetch("read")
raise unless libs==f["libraries"]["loaded"]
input=f.fetch("inputs")
expected=input.fetch("files")
def digest(files)
  Digest::SHA256.hexdigest(files.sort.map{|p,h|"#{p}\0#{h}\n"}.join)
end
raise unless digest(expected)==input.fetch("digest")
actual=Dir.chdir(app) do
  Dir.glob(input.fetch("patterns")).uniq.reject{|p|p.start_with?("sig/sigfactory/")}.select{|p|File.file?(p)}.sort.to_h do |p|
    [p,Digest::SHA256.file(p).hexdigest]
  end
end
raise unless (actual.keys-expected.keys).empty?
rendered={"Steepfile"=>Sigfactory::Init.steepfile(%w[app lib],libs),
  "config/sigfactory.rb"=>Sigfactory::Init.config([])+"\nSigfactory.types_from_bodies = true\nSigfactory.check_templates = true\n"}
Dir.mkdir("#{out}/config")
rendered.each do |path,bytes|
  raise if actual.key?(path)
  File.binwrite("#{out}/#{path}",bytes)
  actual[path]=Digest::SHA256.file("#{out}/#{path}").hexdigest
  raise path unless actual[path]==expected.fetch(path)
end
diff=expected.filter_map{|path,sha|[path,sha,actual[path]] unless actual[path]==sha}
raise unless diff.map(&:first)==["Gemfile.lock"]
File.write("#{out}/manifest.json",JSON.generate({expected:input["digest"],local:digest(actual),diff:,restored:rendered.keys,exact:false}))
File.write("#{out}/libs",libs.join("\n")+"\n")
raw=pin(api,"4fb2f82883c03757eb317c5beae368440f34b7f749a1f51a6bb5893221e8b1d0")
ds=RBS::Parser.parse_signature(raw).last
selected=ds.reject{|d|d.name.to_s.start_with?("::Minitest")}
Dir.mkdir("#{out}/api")
path="#{out}/api/names.rbs"
File.write(path,selected.map{|d|d.location.source+"\n"}.join)
pin(path,"056aadf4722f69d6d42a4dfc9dbef5e2aa767d3c2f56baece0689cf6e7213789")
p [expected.size,expected.size-diff.size,libs.size,selected.size]
