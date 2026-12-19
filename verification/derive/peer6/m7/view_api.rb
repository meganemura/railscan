require_relative "forward_catalog"
base,facts,rails,out=ARGV
views=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("views")
parent=JSON.parse(pin("#{base}/view.json","bf176f25392921bec23584a7c33f8864722a527ab84a2b455c78fe527a34514e"))
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewApi.lean")
raise log unless ok.success? && !log.include?("sorryAx")
api=JSON.parse(log.lines.last).to_h
sources={}
DATA.each_line do |line|
  sha,path,mod,*names=line.split
  bytes=pin("#{rails}/#{path}",sha)
  names.each do |name|
    raise name unless bytes.include?("def #{name}(") || (name=="class_names" && bytes.include?("alias_method :class_names, :token_list"))
    sources[name]=["ActionView::Helpers::"+mod,sha]
  end
end
raise unless sources.keys.sort==api.keys.sort
require_relative "emit_view"
emit_view(base,out,views,parent,api,sources)
__END__
637da821b24ef00bd8f222238ddaf984d267c1a19443e5daa99dfe9473e26f6c capture.rb CaptureHelper capture content_for content_for? provide
17fcbb89087021bbac7bbdef83fba2f769220ebd7554ac870098f32c849fcef0 output_safety.rb OutputSafetyHelper raw safe_join to_sentence
55d2a4656104480b80e07ba0d65f74406f43d17502789ad426d434f1f0031efb tag.rb TagHelper token_list class_names content_tag escape_once cdata_section tag
