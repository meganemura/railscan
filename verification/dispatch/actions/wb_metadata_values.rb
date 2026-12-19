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
sites=[]
paths.grep(/\.rb$/).each do |path|
  next unless File.read(root+"/"+path).include?("serve_metadata_document")
  tree=Prism.parse_file(root+"/"+path)
  raise unless tree.success?
  tree.value.breadth_first_search do |n|
    if Prism::CallNode===n && n.name==:serve_metadata_document
      args=n.arguments.arguments
      raise unless !n.receiver && args.size==2 && Prism::KeywordHashNode===args.last && path.start_with?("test/")
      keys=args.last.elements.filter_map do |pair|
        if Prism::AssocSplatNode===pair
          raise unless pair.value.name==:metadata && n.location.start_line==108
          next ["**",:literal_hash_iteration]
        end
        key=pair.key.unescaped
        next if %w[code body].include?(key)
        [key,pair.value.type]
      end
      sites<<[path,n.location.start_line,keys]
    end
    false
  end
end
p sites.flat_map(&:last).map(&:last).tally
raise unless sites.size==34
file="/client_metadata_document_test_helper.rbs"
src=File.read(base+file)
unless hold.any?
  raise unless src.sub!("**untyped metadata","**(::String | ::Integer | nil | ::Array[::String | ::Integer | nil]) metadata")
end
RBS::Parser.parse_signature(src)
FileUtils.cp_r(base,out)
File.write(out+file,src)
File.write(out+".json",JSON.pretty_generate(boot:boot,sites:sites,held:hold,
  requires:["closed test sites, reviewed constant arrays and iterations, no mutation or rebinding",
    "standard JSON reader redirect list of strings with optional first, default test helper lookup",
    "caller values including rejected documents, no inference from serialization success"],
  verified:false,rename:false))
