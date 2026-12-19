require "digest"
require "json"
require "prism"
require "rbs"
require "fileutils"

root,full,base,out = ARGV
raise if File.exist?(out)
boot = Digest::SHA256.file(full+"/facts.json").hexdigest
raise unless boot == "b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"
files = JSON.parse(File.read(full+"/facts.json")).dig("inputs","files")
edges = []
defaults = []
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::DefNode === n && n.name == :approve!
      kw = n.parameters.keywords.find { _1.name == :admin_confirmed }
      raise unless Prism::FalseNode === kw.value
      defaults << [path,n.location.start_line]
    elsif Prism::CallNode === n && %i[approve! grantable_scope].include?(n.name)
      kw = n.arguments.arguments.last
      raise unless Prism::KeywordHashNode === kw && kw.elements.all? { Prism::AssocNode === _1 }
      entries = kw.elements.select { _1.key.slice == "admin_confirmed:" }
      raise unless entries.one?
      value = entries.first.value
      kind = case value
      when Prism::LocalVariableReadNode
        :forward if value.name == :admin_confirmed && value.depth == 0
      when Prism::CallNode
        :comparison if value.name == :== && value.receiver.slice == "params[:admin]" &&
          value.arguments.arguments.map(&:slice) == ['"1"']
      end
      edges << [path,n.location.start_line,n.receiver.slice,n.name,kind,id]
    end
    false
  end
end
model = "app/models/oauth/device_grant.rb"
raise unless defaults == [[model,68]]
raise unless edges.map { _1.take(5) }.sort == [
  ["app/controllers/oauth/authorizations_controller.rb",109,"Oauth::AuthorizationCode",:grantable_scope,:comparison],
  ["app/controllers/oauth/device_verifications_controller.rb",43,"@grant",:approve!,:comparison],
  [model,72,"self.class",:grantable_scope,:forward]]
revoked = ENV.fetch("REVOKE","").split
inputs = {}
changes = {}
FileUtils.cp_r(base,out)
%w[device_grant scoped/class_methods].each do |stem|
  path = "#{out}/oauth/#{stem}.rbs"
  src = File.read(path)
  inputs[stem] = Digest::SHA256.hexdigest(src)
  deps = %w[closed equality grant]
  deps += %w[authorization forward] if stem.include?("/")
  pattern = stem == "device_grant" ? /^  def approve!: .*?admin_confirmed: untyped/ : /^(?:  def grantable_scope: |    \| ).*?admin_confirmed: untyped/
  count = src.scan(pattern).size
  raise unless (1..2).cover?(count)
  blocked = deps & revoked
  changes[stem] = [count,deps,blocked]
  next unless blocked.empty?
  src.gsub!(pattern) { _1.sub("admin_confirmed: untyped","admin_confirmed: bool") }
  RBS::Parser.parse_signature(src)
  File.write(path,src)
end
File.write(out+".json",JSON.pretty_generate({boot:,edges:,defaults:,inputs:,changes:,
  assumes:["closed stable dispatch, DeviceGrant callback receiver and scoped concern",
    "ordinary parsed request equality returns true or false; no custom equality",
    "no keyword rebinding or external invocation"],verified:false,rename:false}))
p changes
