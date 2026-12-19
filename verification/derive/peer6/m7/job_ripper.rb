require "ripper"
require "digest"
require "json"
app,out=ARGV
def read_class(app,path,owner,sha)
  raw=File.read("#{app}/#{path}.rb")
  raise unless Digest::SHA256.hexdigest(raw)==sha
  classes=Ripper.sexp(raw).fetch(1).select{|x|x[0]==:class}
  raise unless classes.one? && classes.first[1].dig(1,1)==owner
  classes.first[3][1]
end
def get_body(ds,name,side=:def)
  i=side==:def ? 1 : 3
  ms=ds.select{|x|x[0]==side && x[i][1]==name}
  raise unless ms.one?
  m=ms.first
  raise if side==:defs && m[1].dig(1,1)!="self"
  if name=="perform"
    args=m[i+1]
    raise unless args.first==:paren && args[1].compact.map(&:class)==[Symbol,Array] &&
      args.dig(1,3,0)==:rest_param && args.dig(1,3,1,1)=="args"
  end
  raise unless m.last.first==:bodystmt && m.last.drop(2).all?(&:nil?)
  m.last[1]
end
def clean(x)
  return unless Array===x
  raise x.first.to_s if %i[return return0 break next redo retry rescue ensure yield yield0 super zsuper args_forward].include?(x.first)
  raise x[1] if x.first==:@ident && %w[args binding eval local_variables].include?(x[1])
  x.each{|y|clean(y)}
end
def send_node(selector,body) = {send:{selector:,body:}}
def lower(xs,links={})
  t=xs.last
  clean(t)
  term=case t.first
  when :if
    raise if t[3]
    {ifEnd:{arm:lower(t[2],links)}}
  when :if_mod
    raise unless t[2][0]==:command && t[2][1][1]=="raise"
    {ifEnd:{arm:"raiseError"}}
  when :method_add_arg
    callee=t[1]
    args=t.dig(2,1,1)
    if callee.first==:fcall && callee.dig(1,1)=="system"
      options=args.last
      raise unless args.size==2 && options.first==:bare_assoc_hash && options[1].one?
      pair=options[1].first
      raise unless pair.dig(1,1)=="exception:" && pair.dig(2,1,1)=="true"
      "systemBang"
    else
      raise unless callee.first==:call && callee.dig(2,1)=="." && args.one?
      case [callee.dig(1,1,1),callee.dig(3,1)]
      when ["connection","execute"]
        raise unless args.first[1].size==2 && args.first.dig(1,1,1)=="PRAGMA wal_checkpoint(TRUNCATE)"
        "query"
      when ["Mastodon","add_list_accounts"]
        raise unless args.first.dig(1,1)=="add_ids"
        send_node("mastodonAdd",links.fetch(:add))
      else raise callee.inspect
      end
    end
  when :method_add_block
    raise unless t.dig(1,1,1,1,1,1)=="SolidCache" && t.dig(1,1,1,2,1)=="Record" &&
      t.dig(1,1,3,1)=="with_shard" && t.dig(1,2,1,1,0,1,1,1)=="rack_attack"
    calls=t[2].last
    raise unless calls.one? && calls.first.dig(1,1,1)=="checkpoint"
    send_node("withShard",send_node("checkpoint",links.fetch(:checkpoint)))
  else raise t.first.to_s
  end
  xs[0...-1].reverse_each do |x|
    if %i[if_mod unless_mod].include?(x.first) && x.last==[:return0]
      clean(x[1])
      term={(x.first==:unless_mod ? :returnUnless : :returnIf)=>{rest:term}}
    else
      clean(x)
      term={statement:{rest:term}}
    end
  end
  term
end
extra=read_class(app,"extras/mastodon","Mastodon","a5f8d5ad4b6499e12279678b91d47d5f9891975ce1dcf4ea8a260aa8df46d421")
jobs=[
  ["mastodon_sync_list_job","MastodonSyncListJob",400,"802566069f49b857a4d01c91186c73c52135f236186a1a421a40f7bbe2c15261"],
  ["restic_job","ResticJob",427,"9db96f2d96606eeca95b61c73a02e1cb3b5586e27863414ebf240ba8f1b8f3fb"],
  ["wal_checkpoint_job","WalCheckpointJob",444,"c9dbdde9c284d59100ca512a2f8efccd4984bc8e18e0f7ffc079784263380319"]
]
rs=jobs.map do |file,owner,index,source|
  ds=read_class(app,"app/jobs/#{file}",owner,source)
  links={}
  links[:add]=lower(get_body(extra,"add_list_accounts",:defs)) if index==400
  links[:checkpoint]=lower(get_body(ds,"checkpoint")) if index==444
  {owner:"::"+owner,index:,source:,body:lower(get_body(ds,"perform"),links)}
end
File.write("#{out}/ripper.json",JSON.generate(rs))
raise unless Digest::SHA256.file("#{out}/ripper.json").hexdigest=="98d3030729fa80db0e027735c7a53e71149c070256358f941523e6a79fc76953"
