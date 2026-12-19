require "tempfile"
require "front_matter_parser"
["","plain","---\ncount: 3\n---\nbody","---\nflag: false\n---\n"].each do |text|
  Tempfile.create(["fixture",".md"]) do |file|
    file.write(text)
    file.flush
    parsed=FrontMatterParser::Parser.parse_file(file.path)
    raise unless parsed.is_a?(FrontMatterParser::Parsed) && String===parsed.content
    raise unless parsed["missing"].nil?
    raise if text.include?("count:") && parsed["count"]!=3
  end
end
raise unless FrontMatterParser::Parsed.new(content:nil,front_matter:{}).content.nil?
base,full,held,content,*single=ARGV
read=->(dir){ File.read(dir+"/demo_content.rbs") }
raise unless read[base]==read[held]
raise unless [full,*single].map { read[_1].scan("::FrontMatterParser::Parsed front_matter").length }==[2,1,1]
raise unless read[content].sub("def content: () -> untyped","def content: () -> ::String")==read[full]
