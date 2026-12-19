require_relative "forward_catalog"
base,facts,rails,out=ARGV
views=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b")).fetch("views")
parent=JSON.parse(pin("#{base}/view.json","5e4f740a12faf1b25b038f2f4c8fbbf1d9b3595a1de173b22a6b5ba4f6de22d3"))
require_relative "emit_view"
sources={}
DATA.each_line do |line|
  sha,path,provider,*names=line.split
  body=pin("#{rails}/#{path}",sha)
  names.each do |name|
    raise name unless body.include?("helper_method :#{name}") && body.include?("def #{name}")
    sources[name]=["controller:ActionController::#{provider}",sha]
  end
end
log,ok=Open3.capture2e("lean","--run","#{__dir__}/ViewRequest.lean")
raise log unless ok.success? && !log.include?("sorryAx")
methods=%w[content_security_policy? content_security_policy_nonce protect_against_forgery? embed_authenticity_token? form_authenticity_token]
raise unless sources.keys==methods
api=methods.zip(log.lines.last(5).map(&:strip)).to_h
emit_view(base,out,views,parent,api,sources)
__END__
52f8228f66157c733da6eb08d1fbc94792ac7dcdd65a54a720089c059aa30be2 content_security_policy.rb ContentSecurityPolicy content_security_policy? content_security_policy_nonce
c7632a2677067c0c1850ac92ffde54959eb4e7c5d6866b8cd000e6a6c707070d request_forgery_protection.rb RequestForgeryProtection protect_against_forgery? embed_authenticity_token? form_authenticity_token
