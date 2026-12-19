require "action_controller"
require "tempfile"
require "json"
Dir.mktmpdir do |dir|
  file=File.join(dir,"e")
  run=lambda do |key|
    raise unless system({"HOLD"=>key},Gem.ruby,File.join(__dir__,"wb_reflect_evidence.rb"),*ARGV,file)
    JSON.parse(File.read(file))
  end
  good=run.call("")
  raise unless good["candidate"]=="Page#body"
  good["requires"].each do |dep|
    held=run.call(dep)
    raise if held["candidate"] || held["guarded"]
  end
end
Tempfile.create do |file|
  inputs=[nil,true,false,0,-1,2.3,Float::INFINITY,Float::NAN,["body"],ActionController::Parameters.new(body:"body"),
          ActionDispatch::Http::UploadedFile.new(tempfile:file),"body",:body]
  match=->(v){ "markdown_#{v}"=="markdown_body" }
  raise unless inputs.select(&match)==["body",:body]
  alternate=Class.new(Array){def to_s = "body"}.new
  raise unless match.call(alternate) && !alternate.is_a?(String)
  raise unless "markdown_#{1}"=="markdown_1"
  p [inputs.size,inputs.count(&match)]
end
