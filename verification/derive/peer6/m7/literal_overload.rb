require "rbs"
require "digest"
require "open3"
require "fileutils"
dir=ARGV.fetch(0)
base=File.read("#{dir}/response.rbs")
raise unless Digest::SHA256.hexdigest(base)=="776a799cc08959237963acd2e96851b09edfe6c74e3525f84093d2e7fb1cd903"
adjusted=base.gsub("[X < (true | nil)] (X) -> X"){"(true) -> true | #{$&}"}
             .sub("[X < (::Integer | nil | false)] (X) -> X"){"(false) -> false | #{$&}"}
def types(raw)
  RBS::Parser.parse_signature(raw).last.flat_map do |c|
    c.members.map{|m|[[c.name.to_s,m.name.to_s],m.overloads.map{|o|o.method_type.to_s}]}
  end
end
before,after=types(base),types(adjusted)
raise unless before.size==94 && after.size==94
changes=[]
before.zip(after).each do |(key,x),(k,y)|
  raise unless key==k
  next if x==y
  lit=key.last=="filtered_count=" ? "false" : "true"
  raise unless y==["(#{lit}) -> #{lit}",*x]
  changes<<key
end
raise unless changes.sort==[["::Comment","previewing="],["::Story","editing_from_suggestions="],["::Story","previewing="],["::Tag","filtered_count="]]
sample=<<~RB
  Story.new.previewing = false
  Category.new.edit_user_id = "wrong"
  Tag.new.filtered_count = "wrong"
  Story.new.fetched_response = 1
  Story.new.previewing = true
  Category.new.edit_user_id = 3
  Tag.new.filtered_count = false
  HatRequest.new.rejection_comment = true
  Story.new.editing_from_suggestions = true
  Comment.new.previewing = true
  Comment.new.previewing = false
  Story.new.editing_from_suggestions = false
  Tag.new.filtered_count = true
  Story.new.previewing = nil
  Tag.new.filtered_count = nil
  Tag.new.filtered_count = 3
RB
bad=[1,2,3,4,11,12,13]
{"baseline"=>base,"literal"=>adjusted}.each do |name,s|
  root="#{dir}/#{name}"
  FileUtils.mkdir_p("#{root}/sig")
  Dir.chdir(root) do
    File.write("sig/response.rbs",s)
    File.write("Steepfile",%Q{target :app do\n  signature "sig"\n  check "check.rb"\nend\n})
    File.write("check.rb",sample)
    system("rbs","-I","sig","validate",exception:true)
    log,status=Open3.capture2e("steep","check","-j1")
    File.write("check.log",log)
    lines=log.scan(/^check\.rb:(\d+):\d+: \[error\]/).flatten.map(&:to_i).sort
    p [name,lines]
    raise unless status.exitstatus==1 && lines==(name=="baseline" ? (bad+[5,7,9,10]).sort : bad) &&
      log.include?("Detected #{lines.size} problems from 1 file")
  end
end
