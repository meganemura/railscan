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
edges=Hash.new { |h,k| h[k]=[] }
paths.grep(%r{^app/.*\.rb$}).each do |path|
  id=Digest::SHA256.file(root+"/"+path).hexdigest
  tree = Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode === n && %i[update_access update_with_access given_ids update_accesses render_errors].include?(n.name)
      next if n.name == :render_errors && path != "app/controllers/books_controller.rb"
      edges[n.name] << [path,n.location.start_line,n.receiver&.slice,id]
    end
    false
  end
end
expected = {update_access:[51,77,12,106],update_with_access:[60],given_ids:[60,60],update_accesses:[27,55],render_errors:[34,64]}
raise edges.inspect unless edges.transform_values { _1.map { |v| v[1] }.sort } == expected.transform_values(&:sort)
pairs = [false,true].repeated_permutation(2).map do |e,r|
  [e,r,e != r ? "reject" : e ? "both after successful update" : "no forwarding, possible resync"]
end
input=File.read(base+"/books_controller.rbs")
raise unless input.match?(/def book_params: .* -> ::ActionController::Parameters$/)
raise unless input.match?(/def given_ids: .* -> ::Array\[::Integer\]\?$/)
path="/book/accessable.rbs"
src=File.read(base+path)
raise unless src.include?("?editors: ::Array[::Integer]?, ?readers: ::Array[::Integer]?")
rules=[
 ["untyped attributes","::ActionController::Parameters attributes",%w[params]],
 ["editors: untyped","editors: ::Array[::Integer?]",%w[ids paired pluck seed request]],
 ["readers: untyped","readers: ::Array[::Integer]",%w[ids paired pluck request persisted]]]
rules.each do |from,to,deps|
  next if hold.intersect?(deps)
  raise unless src.scan(from).one? && src.sub!(from,to)
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+path,src)
File.write(out+".json",JSON.pretty_generate({boot:boot,edges:edges,pairs:pairs,rules:rules,held:hold,
  assumptions:{params:"normal permit result forwarded unchanged",paired:"paired guard survives update, no element mutation",
  request:"normal map returns Integer elements",persisted:"current user has integer id",seed:"demo id may be nil after rollback",
  pluck:"scalar integer ids",ids:"closed entries and ordinary lookup"},
  invalidate:"replay on changed entry, write, caller contract, schema or callback",verified:false,rename:false}))
