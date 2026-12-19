require_relative "wb_cache_guard"
# Finite abstraction of completed steps on one controller. An exception
# before a write stutters. After a write the prefix itself remains reachable.
def closure(relax=nil)
  start=[:undefined,:other]
  paths={start=>[]}
  queue=[start]
  until queue.empty?
    state=queue.shift
    cache,tag=state
    edges={session_or_api:[cache,:other]}
    if cache==:undefined
      edges[:lookup_nil]=[:nil,tag]
      edges[:lookup_token]=[:token,tag]
    end
    edges[:resume_success]=[:token,:oauth] if cache==:token
    edges[:external_tag]=[cache,:oauth] if relax==:external_tag
    edges[:invalidate]=[:nil,tag] if relax==:invalidate
    # Outer miss suspended before assignment. Nested resume fills the
    # cache and marks OAuth. Outer assignment then installs nil.
    edges[:nested_resume_then_outer_nil]=[:nil,:oauth] if relax==:reentry && cache==:undefined
    edges.each do |event,dest|
      next if paths.key?(dest)
      paths[dest]=paths.fetch(state)+[event]
      queue<<dest
    end
  end
  paths.map{|(cache,tag),trace|{cache:,tag:,trace:,bad:tag==:oauth && cache!=:token}}
end
root,tree,out=ARGV
site=CacheGuard.site(root)
contracts=%w[authentication/token_lookup oauth/access_token].to_h do |name|
  path=File.join(tree,name+".rbs")
  [name,Digest::SHA256.file(path).hexdigest]
end
raise unless contracts["authentication/token_lookup"]=="004d24402b54731985a4ee93aae25f79024db1c8fea29cd672964363dd5605fe"
access=File.readlines(File.join(tree,"oauth/access_token.rbs"))
rows=access.grep(/def (self\.)?find_active_by_raw_token:/)
raise unless rows.size==3 && rows.all?{|l|l.strip.end_with?("(::Oauth::AccessToken | nil)")}
states=closure
raise unless states.size==4 && states.none?{|s|s[:bad]}
witnesses=%i[external_tag invalidate reentry].to_h do |premise|
  [premise,closure(premise).find{|s|s[:bad]} || raise]
end
File.write(out,JSON.pretty_generate({site:,contracts:,states:,witnesses:,
  requires:["fresh isolated controller","no reentrant or concurrent lookup during miss",
  "no other writes or mutation of inquiry","ordinary stable dispatch and relation delegation",
  "StringInquirer predicate tests exact tag","token lookup returns token or nil"],
  global:"::Oauth::AccessToken?",guarded:"::Oauth::AccessToken",verified:false,rename:false}))
raise unless contracts.fetch("oauth/access_token")=="e5ee76792f0197333b7da4b35fb9c1c7f0a9b85e3996f2b463a65c1673fc6c20"
input=File.read(File.join(tree,"authentication/token_lookup.rbs"))
output=input.sub(/^  def find_access_token_by_header: .* -> untyped$/){|line|line.sub(/untyped$/,"::Oauth::AccessToken?")}
raise if input==output
File.write(out+".rbs",output)
