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
raise unless system("git","-C",root,"diff","--quiet","HEAD","--","db/schema.rb")
schema=File.read(root+"/db/schema.rb")
raise unless schema.include?('t.json "redirect_uris"')
path="/oauth/client.rbs"
src=File.read(base+path)
parent=File.read(base+"/oauth/client/metadata_document.rbs")
raise unless src.include?("include ::Oauth::Client::MetadataDocument") &&
  parent.match?(/def metadata_document_host: .* -> \(::String \| nil\)$/)
sites=[]
paths.grep(%r{^(app|test)/.*\.rb$}).each do |file|
  ast=Prism.parse_file(File.join(root,file))
  raise file unless ast.success?
  ast.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:redirect_destination
      sites << [file,n.message_loc.start_line,n.receiver&.slice]
    end
    false
  end
end
raise unless sites.map { _1[1] }.sort==[135,139,146]
raise unless sites.all? { _1.first=="app/models/oauth/client.rb" }
templates=paths.grep(/\.erb$/).select { File.read(root+"/"+_1).include?("redirect_destination") }
raise unless templates.size==2
plans=[
 ["self.redirect_destination","untyped redirect_uri","[Input < ::_ToStr] (Input redirect_uri) ?{ (?) -> untyped } -> (Input | ::String | nil)",%w[parse domain]],
 ["redirect_destination","()","() ?{ (?) -> untyped } -> ::String?",%w[parse json]],
 ["home","()","() ?{ (?) -> untyped } -> ::String?",%w[parse json host]]]
plans.each do |name,needle,type,keys|
  next if hold.intersect?(keys)
  lines=src.lines.select { _1.start_with?("  def #{name}: ") }
  raise unless lines.one? && lines.first.include?(needle) && lines.first.end_with?(" -> untyped\n")
  src.sub!(lines.first,"  def #{name}: #{type}\n")
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+path,src)
File.write(out+".json",JSON.pretty_generate({boot:boot,sites:sites,templates:templates,plans:plans,held:hold,
  schema:Digest::SHA256.hexdigest(schema),requires:{parse:"standard URI parser and scheme registry; ordinary host String or nil",
    domain:"supported input contract only; not proof every caller conforms",
    json:"first element standard decoded JSON with no custom coercion or dirty writes; non-strings raise before return",
    host:"ordinary concern lookup, no replacement"},
  invalidate:"on reader, parser, scheme, decode or host change recheck dependent paths",
  unknown:"external or template input conformance, exceptions",verified:false,rename:false}))
