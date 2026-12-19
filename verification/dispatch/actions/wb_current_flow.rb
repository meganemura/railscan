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
writes = []
files.each do |path,id|
  next unless path.start_with?("app/") && path.end_with?(".rb")
  raise path unless Digest::SHA256.file(root+"/"+path).hexdigest == id
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && n.receiver&.slice == "Current" && %i[session= user= set].include?(n.name)
      writes << [path,n.location.start_line,n.name,n.arguments.arguments.map(&:slice),id]
    end
    false
  end
end
auth = "app/controllers/concerns/authentication.rb"
raise writes.inspect unless writes.map { _1.take(4) }.sort == [[auth,77,:user=,["access_token.user"]],[auth,81,:user=,["api_token.user"]],[auth,155,:session=,["session"]]]
inputs = {}
read = lambda do |name|
  src = File.read("#{base}/#{name}.rbs")
  inputs[name] = Digest::SHA256.hexdigest(src)
  src
end
blocked = ENV.fetch("REVOKE","").split
blocked << "session" unless read.call("authentication").include?("def authenticated_as: (::Session session)")
blocked << "association" unless read.call("session").lines.grep(/def user: /).map(&:strip).sort ==
  ["%a{pure} def user: () -> ::User?", "def user: () -> ::User"]
mode = ENV.fetch("MODE_CURRENT","writer")
src = read.call("current")
FileUtils.cp_r(base,out)
unless (blocked & %w[closed session]).any?
  result = blocked.include?("association") ? "untyped" : "::User?"
  src.gsub!(/def (self\.)?session=: \(untyped value\)(.*) -> untyped$/) do
    "def #{$1}session=: (::Session value)#{$2} -> #{result}"
  end
  if mode == "global" && !blocked.include?("association")
    src.gsub!(/def (self\.)?session: (.*) -> untyped$/, 'def \1session: \2 -> ::Session?')
    src.gsub!(/def (self\.)?user: (.*) -> untyped$/, 'def \1user: \2 -> ::User?')
  end
end
RBS::Parser.parse_signature(src)
File.write(out+"/current.rbs",src)
File.write(out+".json",JSON.pretty_generate({boot:,inputs:,writes:,mode:,blocked:,verified:false,rename:false,
  assumptions:["closed direct setter calls, no reflection, stable CurrentAttributes proxy",
    "super stores input, immediate session reader observes that object, user association intact",
    "writer returns User or nil; assignment expression separately returns Session",
    "global arm requires all user and session writes constrained including resets"]}))
if mode == "actions"
  routes = {
    "oauth/authorization_code"=>["  def self.generate!:", "user: untyped","user: ::User",["auth"]],
    "oauth/device_grant"=>["  def approve!:","untyped user","::User user",["device"]],
    "oauth/scoped/class_methods"=>["  def grantable_scope:","user: untyped","user: ::User",["auth","device"]]
  }
  changes = {}
  routes.each do |stem,(prefix,from,to,needs)|
    text = read.call(stem)
    rows = text.lines
    start = rows.index { _1.start_with?(prefix) } or raise stem
    missing = (needs+%w[closed session association intact callbacks]) & blocked
    changes[stem] = [needs,missing]
    next unless missing.empty?
    i = start
    loop do
      rows[i].sub!(from,to) or raise stem
      i += 1
      break unless rows[i]&.strip&.start_with?("|")
    end
    RBS::Parser.parse_signature(rows.join)
    File.write("#{out}/#{stem}.rbs",rows.join)
  end
  proof = JSON.parse(File.read(out+".json"),symbolize_names:true)
  proof.merge!(inputs:,changes:,session_paths:{
    auth:[["authorizations_controller",19,31,109]],
    device:[["device_verifications_controller",10,43],["device_grant",68,72]],
    required:["session discriminator set only after authenticated_as L155-156",
      "performed forbidden response halts before action at ensure_signed_in_with_a_session L119",
      "valid persisted Session has live User, no callback overwrite or reset through last read",
      "only frozen calls enter these methods; stable scope concern and class dispatch"]})
  File.write(out+".json",JSON.pretty_generate(proof))
end
