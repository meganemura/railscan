require "json"
require "prism"
require_relative "inputs238"
root=ARGV.fetch(0)
src,_,_,pins=Inputs238.read(root,"verify230")
sha=Digest::SHA256.file("tmp/ix136/extras/sponge.rb").hexdigest
raise unless sha=="54d0301602dc988643b53c59937e6703a2a94cc6ed1e13f8acd67b0bc500a0a2"
held=ENV.fetch("HOLD","").split(",")
proof=[]
%w[fetch_email_blocklist_job fetch_iana_tlds_job].each do |job|
  path="app/jobs/#{job}.rb"
  tree=Prism.parse(src.fetch(path)).value
  methods=tree.statements.body.first.body.body.grep(Prism::DefNode).to_h{|d|[d.name,d]}
  perform=methods.fetch(:perform).body.body
  guard=perform.fetch(1)
  raise unless guard.predicate.slice=="response.nil? || response.body.nil?" && guard.statements.body.first.name==:raise
  call=perform.fetch(2).value
  raise unless call.slice=="decode_response(response)"
  email=methods.key?(:request_blocklist)
  dispatch=email ? methods[:request_blocklist].body.body.last : perform.first.value
  raise unless dispatch.name==:fetch && (email ? dispatch.arguments.arguments[1].slice==":get" : dispatch.arguments.arguments.one?)
  sig=File.read("tmp/pre309-#{job}.rbs")
  get=%w[sponge_success stable_lookup normal_get]
  arg=get+%w[closed_private raise_exits core_nil]
  rules=[[:decode_response,"untyped response","::Net::HTTPSuccess response",arg+%w[stable_body]]]
  if email
    rules<<[:request_blocklist,"} -> untyped","} -> ::Net::HTTPSuccess?",get+%w[stable_body]]
  else
    decode=arg+%w[stable_body string_split array_chain core_join]
    rules<<[:decode_response,"} -> untyped","} -> ::String",decode]
    rules<<[:write_iana_tlds,"untyped iana_tlds_content","::String iana_tlds_content",decode]
    rules<<[:tlds,"} -> untyped","} -> ::Array[::String]",%w[file_read string_split rescue_empty_array stable_lookup]]
  end
  rules.each do |name,from,to,deps|
    matches=sig.lines.select{|s|s.match?(/def (?:self\.)?#{name}:/)}
    raise unless matches.one? && matches.first.scan(from).one?
    # The nominal response fact can survive while the downstream checker
    # assumes a stronger body contract. Keep evidence off the RBS surface.
    logical=to.include?("::Net::HTTPSuccess") ? deps-["stable_body"] : deps
    supported=!held.intersect?(logical)
    active=!held.intersect?(deps)
    sig.sub!(matches.first,matches.first.sub(from,to)) if active
    proof<<{path:,name:,from:,to:,logical:,supported:,deps:,active:,fetch:dispatch.location.start_line,guard:guard.location.start_line,call:call.location.start_line}
  end
  File.write("#{root}/sig/sigfactory/#{job}.rbs",sig)
end
File.write("#{root}/jobs309-proof.json",JSON.pretty_generate({pins:,sha:,proof:}))
