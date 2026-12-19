require "json"
require "digest"
require "prism"
root,out=ARGV
file="app/controllers/stories_controller.rb"
input=File.join(root,file)
target=File.join(out,file)
raise if File.identical?(input,target)
src=File.read(input)
raise unless Digest::SHA256.hexdigest(src)=="cca0f6c90d102371da1d8fe839cfcdcd207cedfadd23ba1ed73d891de3947cbd"
proof=JSON.parse(File.read("#{out}/story-proof.json"))
valid=proof.fetch("entries").select{|r|r["valid"]}.map{|r|r.fetch("line")}
lines=src.lines
annotations={}
annotations[344]="::Story" if valid.include?(346)
annotations[577]="::story_unsaved_1526" if [578,579].all?{|n|valid.include?(n)}
annotations.clear if ENV["RESET"]
alias_path=File.join(out,"sig/dispatch1526.rbs")
File.write(alias_path,annotations.key?(577) ? "type story_unsaved_1526 = (::Story & ::Story::_Unsaved)\n" : "")
annotations.each do |n,type|
  raise unless lines[n-1].strip=="format.json {"
  lines[n-1]=lines[n-1].chomp+" # @type ivar @story: #{type}\n"
end
def shape(s)
  a=Prism.parse(s)
  raise unless a.success?
  positions=[]
  a.value.breadth_first_search do |n|
    l=n.location
    positions<<[n.type,l.start_line,l.start_column,l.end_line,l.end_column]
    false
  end
  positions
end
raise unless shape(src)==shape(lines.join)
File.write(target+".new",lines.join)
File.rename(target+".new",target)
p annotations
