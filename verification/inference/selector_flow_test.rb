# frozen_string_literal: true
require_relative "selector_flow"
source = <<~'SRC'
  def emit(name)
    a = :"#{name}_path"
    b = :"#{name}_url"
    forward(a)
    install(b)
  end
  def forward(key)
    install(key)
  end
  def install(key)
    mod.define_method(key) {}
    forward(key)
  end
SRC
digest = Digest::SHA256.hexdigest(source)
flow = SelectorFlow.new(source)
proof = flow.infer(:install,0,closed_digest: digest)
raise unless proof.fetch(:patterns).size == 2
%w[user_path user_url _path _url].each { raise unless SelectorFlow.possible?(proof,_1) }
%w[path url user_path? size].each { raise if SelectorFlow.possible?(proof,_1) }
raise unless SelectorFlow.possible?(flow.infer(:install,0),"size")
changed = SelectorFlow.new(source.sub("_url","size"))
raise unless SelectorFlow.possible?(changed.infer(:install,0,closed_digest: digest),"size")
[
  source.sub("forward(a)", "a = external; forward(a)"),
  source.sub("forward(a)", "each { a = :size }; forward(a)"),
  source.sub("forward(a)", "forward(*args)"),
  source.sub("forward(a)", "forward(external)"),
  source.sub("forward(a)", 'forward("mutable")'),
  source.sub("forward(a)", "forward(a) if ok"),
  source[source.index("def forward")..],
  source + "def other(x); install(x); end"
].each do |code|
  raise code if SelectorFlow.new(code).infer(:install,0,closed_digest: Digest::SHA256.hexdigest(code))
end
if ARGV.first
  source = File.read(ARGV.first)
  result = SelectorFlow.new(source).infer(:define_url_helper,1)
  raise unless result.fetch(:patterns).sort == [[nil,"_path"],[nil,"_url"]]
  raise if result.fetch(:closed)
  p result
end
