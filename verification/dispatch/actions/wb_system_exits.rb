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
pins={"capy"=>"42dba720578ea1ca65fd7a41d163dd368502c191804558f6e0f71b391054aeef",
 "web"=>"09edf1b7fc360e0570bac609676f804ed527fe0b2f285e03233561e29b0ec105"}
pins.each do |name,sha|
  path=ENV.fetch(name.upcase,"")
  hold<<name unless File.file?(path) && Digest::SHA256.file(path).hexdigest==sha
end
lock=File.read(root+"/Gemfile.lock")
raise unless lock.include?("capybara (3.40.0)") && lock.include?("selenium-webdriver (4.51.0)")
tree=Prism.parse_file(root+"/test/test_helpers/system_test_helper.rb")
raise unless tree.success?
rules={"sign_in"=>[:assert_selector,"true",%w[capy matcher]],
 "fill_house_editor"=>[:execute_script,"nil",%w[capy web driver script]]}
FileUtils.cp_r(base,out)
path=out+"/system_test_helper.rbs"
src=File.read(path)
rules.each do |name,(terminal,result,deps)|
  method=tree.value.breadth_first_search{|n|Prism::DefNode===n && n.name.to_s==name}
  tail=method.body.body.last
  raise unless tail.name==terminal && tail.receiver.nil?
  next if hold.intersect?(deps+%w[all lookup])
  row=src.lines.find{|l|l.include?("def #{name}:") && l.end_with?("} -> untyped\n")} or raise
  src.sub!(row,row.sub("} -> untyped","} -> "+result))
end
RBS::Parser.parse_signature(src)
File.write(path,src)
File.write(out+".json",JSON.pretty_generate({boot:boot,pins:pins,rules:rules,held:hold,
 requires:{lookup:"standard system test host and DSL without overrides",
 matcher:"generated assertion delegates to selector verification, normal true, failure raises",
 driver:"pinned Selenium synchronous bridge preserves JSON null as nil",
 script:"only fixed test literal entry, standard escaping, no explicit return; WebDriver serializes undefined to null"},
 verified:false,rename:false}))
